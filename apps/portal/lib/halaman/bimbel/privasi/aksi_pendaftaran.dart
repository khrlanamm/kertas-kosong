import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_anggota.dart';
import '../../../data/bimbel/model_bank.dart' show SoalBank;
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/model.dart' show JenisProgram, StatusPendaftar;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../tema.dart';
import '../../../util/bimbel/draf_form.dart';
import '../../../widget/umum.dart' show tampilkanPesanDi;
import '../daftar/form/batal_daftar.dart' show teksDaftarLagi;
import 'aksi_akun.dart' show akibatKeluar, bisaAjukanSoal, pesanSisaData;
import 'dialog_ketik.dart';

/// Kata yang harus diketik untuk menghapus satu pendaftaran.
const String kataHapusPendaftaran = 'HAPUS';

/// Tombol "Hapus pendaftaran ini" untuk satu pendaftaran di "Pendaftaran di program lain" (Data saya): bimbel dan seminar,
/// peran dan status apa pun, lewat `keluarProgram`. Pendaftar yang ditolak dan peserta seminar tidak punya keanggotaan, jadi
/// tombol "Keluar dari program" tidak ada untuknya; tanpa tombol ini mereka hanya bisa menghapus datanya (foto wajah, alamat,
/// tanggal lahir, berkas) dengan menghapus seluruh akun (kontrak 8.2, A-76, A-219).
class AksiHapusPendaftaran extends ConsumerStatefulWidget {
  const AksiHapusPendaftaran({super.key, required this.pendaftar, this.program, required this.soal, this.padaSelesai});

  final PendaftarProgram pendaftar;
  final ProgramBimbel? program;

  /// Semua soal bank yang ditulis pemilik akun; null bila belum atau gagal dimuat.
  final List<SoalBank>? soal;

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
    // Yang ditolak tidak diberi tahu cara mendaftar lagi: kartu statusnya menulis bahwa ia tidak bisa mendaftar lagi di program itu.
    final daftarLagi = p.status == StatusPendaftar.ditolak ? '' : ' ${teksDaftarLagi(widget.program, p.peran, ref.read(jamServerProvider).sekarang())}';
    final ya = await konfirmasiKetikGulir(
      context,
      judul: 'Hapus pendaftaran ini?',
      isi: seminar
          ? 'Pendaftaranmu di $nama dan semua datanya di seminar itu (data pendaftaran, jawaban dan berkas yang kamu unggah, '
                'catatan hadir, jawaban formulir kabar, dan sertifikat) dihapus permanen dan tidak bisa dikembalikan. Sertifikat yang '
                'terhapus tidak bisa dibuka atau diverifikasi lagi. Akunmu dan data di profilmu tetap ada.$daftarLagi'
          : 'Pendaftaranmu di $nama akan dihapus. '
                '${akibatKeluar(widget.soal, tentor: p.peran == PeranProgram.tentor, bisaAjukan: bisaAjukanSoal(ref), program: p.programId)}$daftarLagi',
      ya: 'Hapus pendaftaran',
      kata: kataHapusPendaftaran,
    );
    if (!ya || !mounted) return;
    // Diambil sebelum menunggu: server menghapus dokumen pendaftar lebih dulu, jadi baris dan tombol ini biasanya sudah hilang
    // saat ia menjawab. Pesannya tetap harus sampai.
    final penyampai = ScaffoldMessenger.of(context);
    final fungsi = ref.read(fungsiBimbelProvider);
    final draf = ref.read(penyimpanDrafProvider);
    setState(() => _sibuk = true);
    try {
      final berhasil = await fungsi.keluarProgram(p.programId);
      if (!berhasil) throw const GalatBimbel(kode: 'unknown', pesan: 'Belum berhasil menghapus pendaftaran. Coba lagi.');
      // Draf formulir program ini di browser (semua peran) ikut dihapus: isinya data pribadi yang baru dihapus dari server.
      hapusDrafFormProgram(draf, uid: p.uid, programId: p.programId);
      if (penyampai.mounted) tampilkanPesanDi(penyampai, 'Pendaftaranmu dan datanya di program ini sudah dihapus.');
      widget.padaSelesai?.call();
    } catch (e) {
      if (penyampai.mounted) tampilkanPesanDi(penyampai, '${GalatBimbel.dari(e).pesan}${mounted ? '' : pesanSisaData}', galat: true);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
