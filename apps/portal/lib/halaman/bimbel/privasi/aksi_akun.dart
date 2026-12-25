import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../data/bimbel/model_anggota.dart';
import '../../../data/bimbel/model_bank.dart' show SoalBank;
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/providers.dart';
import '../../../konfigurasi.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/draf_form.dart';
import '../../../widget/umum.dart' show tampilkanPesan, tampilkanPesanDi;
import '../banksoal/penyedia_bank.dart' show aksesTentorProvider;
import 'dialog_ketik.dart';

/// Kata yang harus diketik untuk menghapus akun.
const String kataHapusAkun = 'HAPUS';

/// Kata yang harus diketik untuk keluar dari program. Pendek dan tetap: nama program cukup ada di isi dialog, supaya siswa
/// tidak perlu mengetik judul panjang karakter demi karakter.
const String kataKeluarProgram = 'KELUAR';

/// Pesan saat penghapusan akun tidak terkonfirmasi: batas waktu atau login hilang sesudah panggilan terkirim.
const String pesanHapusDiproses = 'Penghapusan sedang diproses. Kamu dikeluarkan dari portal. Bila akunmu masih bisa dipakai masuk nanti, ulangi penghapusannya.';

const String _soalTetap = 'Soal yang sudah diajukan atau disetujui tetap ada tanpa namamu.';

/// Ditambahkan ke galat `keluarProgram` bila tombol untuk mengulangnya sudah tidak ada: server menghapus pendaftaran dan keanggotaannya
/// lebih dulu, dan tidak mengulang sendiri.
const String pesanSisaData = ' Bila pendaftarannya sudah tidak ada di Data saya, hubungi panitia supaya sisa datanya ikut dihapus.';

/// Pemilik akun masih bisa mengajukan soalnya ke panitia: tentor yang diterima, punya mapel, dan programnya belum selesai.
bool bisaAjukanSoal(WidgetRef ref) => ref.read(aksesTentorProvider).value?.bisaMenulis ?? false;

/// Nasib soal bank yang ditulis pemilik akun saat pendaftaran atau akunnya dihapus (kontrak 8.10); kosong bila ia tidak punya soal.
/// [bisaAjukan]: lihat [bisaAjukanSoal].
String akibatSoal(List<SoalBank> soal, {required bool bisaAjukan}) {
  final hilang = soal.where((s) => s.status.bisaDiubahPenulis).length;
  final saran = bisaAjukan ? 'ajukan dulu bila masih ingin dipakai panitia' : 'isinya bisa kamu simpan dulu lewat Unduh data saya';
  return [
    if (hilang > 0) '$hilang soal bank milikmu yang masih draf atau perlu revisi ikut terhapus; $saran.',
    if (hilang < soal.length) _soalTetap,
  ].join(' ');
}

/// [akibatSoal] untuk isi dialog, diawali spasi. [soal] null berarti daftarnya belum atau gagal dimuat: tentor tetap diberi tahu, tanpa
/// jumlah. [program] diisi untuk keluar dari satu program: hanya soal untuk program itu yang dihitung, dan materi tentor ikut disebut.
String akibatTulisan(List<SoalBank>? soal, {required bool tentor, required bool bisaAjukan, String? program}) {
  final kalimat = soal != null
      ? akibatSoal([for (final s in soal) if (program == null || s.programId == program) s], bisaAjukan: bisaAjukan)
      : tentor
      ? 'Soal bank milikmu yang masih draf atau perlu revisi ikut terhapus. $_soalTetap'
      : '';
  return [
    if (kalimat.isNotEmpty) ' $kalimat',
    if (tentor && program != null) ' Materi yang kamu unggah tetap ada tanpa namamu.',
  ].join();
}

/// Semua yang dihapus `keluarProgram` di satu program bimbel dan yang tetap ada, untuk dialog **Keluar dari program** dan **Hapus
/// pendaftaran ini**.
String akibatKeluar(List<SoalBank>? soal, {required bool tentor, required bool bisaAjukan, required String program}) =>
    'Pendaftaran, keanggotaan, poin, riwayat hadir, abstrak, koreksi poin, hadiah poin, foto dan berkas pendaftaran, jawaban formulir kabar '
    'beserta berkasnya, dan sertifikatmu di program ini dihapus permanen dan tidak bisa dikembalikan. Sertifikat yang terhapus tidak bisa dibuka '
    'atau diverifikasi lagi.${akibatTulisan(soal, tentor: tentor, bisaAjukan: bisaAjukan, program: program)} Hasil tryoutmu tetap tersimpan sampai '
    'akunmu dihapus. Akunmu dan data di profilmu tetap ada.';

/// Aksi yang mengubah atau menghapus data: keluar dari program, hapus akun, dan permintaan menurunkan rekaman. Tiap aksi
/// menjelaskan dengan bahasa awam apa yang dihapus dan apa yang tidak, sejalan dengan kebijakan privasi.
class AksiAkun extends ConsumerStatefulWidget {
  const AksiAkun({super.key, required this.anggota, this.program, required this.soal, required this.admin, this.profilMemuat = false, this.kunciHapus});

  final Keanggotaan? anggota;
  final ProgramBimbel? program;

  /// Semua soal bank yang ditulis pemilik akun; null bila belum atau gagal dimuat.
  final List<SoalBank>? soal;

  /// Akun admin tidak bisa dihapus dari sini.
  final bool admin;

  /// Jenis akun belum diketahui: hapus akun belum boleh ditekan.
  final bool profilMemuat;

  /// Penanda blok "Hapus akun saya", supaya halaman bisa menggulir langsung ke sana (tombol hapus akun di Profil).
  final Key? kunciHapus;

  @override
  ConsumerState<AksiAkun> createState() => _AksiAkunState();
}

class _AksiAkunState extends ConsumerState<AksiAkun> {
  bool _sibuk = false;

  bool get _tentor => widget.anggota?.peran == PeranProgram.tentor;

  Future<void> _keluarProgram() async {
    final k = widget.anggota;
    if (k == null) return;
    final judul = widget.program?.judul.trim() ?? '';
    final nama = judul.isEmpty ? 'program ini' : judul;
    final ya = await konfirmasiKetikGulir(
      context,
      judul: 'Keluar dari program?',
      isi: 'Kamu akan keluar dari $nama. ${akibatKeluar(widget.soal, tentor: _tentor, bisaAjukan: bisaAjukanSoal(ref), program: k.programId)}',
      ya: 'Keluar dari program',
      kata: kataKeluarProgram,
    );
    if (!ya || !mounted) return;
    // Diambil sebelum menunggu: server menghapus keanggotaannya lebih dulu, dan gerbang menutup Data saya yang dibuka di atas Beranda
    // sebelum ia menjawab. Pesannya tetap harus sampai.
    final penyampai = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final fungsi = ref.read(fungsiBimbelProvider);
    final draf = ref.read(penyimpanDrafProvider);
    setState(() => _sibuk = true);
    try {
      final berhasil = await fungsi.keluarProgram(k.programId);
      if (!berhasil) throw const GalatBimbel(kode: 'unknown', pesan: 'Belum berhasil keluar dari program. Coba lagi.');
      // Draf formulir program ini di browser (semua peran) ikut dihapus: isinya data pribadi yang baru dihapus dari server.
      hapusDrafFormProgram(draf, uid: k.uid, programId: k.programId);
      if (penyampai.mounted) tampilkanPesanDi(penyampai, 'Kamu sudah keluar dari program.');
      router.go(Rute.daftar);
    } catch (e) {
      final sisa = mounted && widget.anggota != null ? '' : pesanSisaData;
      if (penyampai.mounted) tampilkanPesanDi(penyampai, '${GalatBimbel.dari(e).pesan}$sisa', galat: true);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  Future<void> _hapusAkun() async {
    final ya = await konfirmasiKetikGulir(
      context,
      judul: 'Hapus akun?',
      isi:
          'Akun, profil, semua pendaftaran, riwayat hadir, poin, abstrak, koreksi poin, hadiah poin, foto profil, jawaban dan berkas pendaftaran, jawaban '
          'formulir kabar beserta berkasnya, sertifikat, dan hasil tryoutmu dihapus permanen dan tidak bisa dikembalikan.'
          '${akibatTulisan(widget.soal, tentor: _tentor, bisaAjukan: bisaAjukanSoal(ref))}',
      ya: 'Hapus akun saya',
      kata: kataHapusAkun,
    );
    if (!ya || !mounted) return;
    final router = GoRouter.of(context);
    final fungsi = ref.read(fungsiProvider);
    final auth = ref.read(layananAuthProvider);
    final draf = ref.read(penyimpanDrafProvider);
    final penanda = ref.read(akunSedangDihapusProvider.notifier);
    setState(() => _sibuk = true);
    penanda.atur(true);
    try {
      var mungkinTerhapus = false;
      try {
        await fungsi.hapusAkunSaya();
      } catch (e) {
        // Server diberi 300 detik dan tetap bekerja walau klien menyerah. Batas waktu atau login yang hilang SESUDAH panggilan
        // terkirim berarti akunnya kemungkinan sudah (atau sedang) terhapus: akun Auth yang sudah hilang membuat panggilan
        // ulang ditolak sebagai belum masuk. Galat lain berarti akunnya masih ada, jadi dibiarkan menjadi galat biasa.
        if (!_kemungkinanTerhapus(e)) rethrow;
        mungkinTerhapus = true;
      }
      // Draf formulir di browser ikut hilang sebelum keluar: isinya data pribadi yang baru saja dihapus dari server.
      hapusSemuaDrafForm(draf);
      if (mungkinTerhapus && mounted) tampilkanPesan(context, pesanHapusDiproses);
      await auth.keluar();
      router.go(Rute.masukHalaman);
    } catch (e) {
      if (mounted) {
        setState(() => _sibuk = false);
        tampilkanPesan(context, _pesanGagalHapus(e), galat: true);
      }
    } finally {
      penanda.atur(false);
    }
  }

  static bool _kemungkinanTerhapus(Object e) {
    final kode = GalatBimbel.dari(e).kode;
    return kode == 'deadline-exceeded' || kode == 'unauthenticated';
  }

  /// Koneksi yang putus saat server bekerja tidak memberi tahu apakah akunnya sudah terhapus.
  static String _pesanGagalHapus(Object e) {
    final g = GalatBimbel.dari(e);
    return g.kode == 'unavailable' ? 'Koneksi terputus. Penghapusan mungkin sudah diproses. Muat ulang halaman untuk memeriksa.' : g.pesan;
  }

  Future<void> _bukaKontak() async {
    try {
      final ok = await launchUrl(Uri.parse('${Konfigurasi.urlWebsite}/kontak'));
      if (!ok && mounted) tampilkanPesan(context, 'Halaman kontak tidak bisa dibuka. Coba lagi nanti.', galat: true);
    } catch (_) {
      if (mounted) tampilkanPesan(context, 'Halaman kontak tidak bisa dibuka. Coba lagi nanti.', galat: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.anggota;
    final nama = widget.program?.judul.trim() ?? '';
    final tema = Theme.of(context).textTheme;
    final hapusDinonaktifkan = _sibuk || widget.admin || widget.profilMemuat;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (k != null) ...[
          _Blok(
            judul: 'Keluar dari program',
            judulStyle: tema.titleSmall,
            penjelasan:
                'Kamu keluar dari ${nama.isEmpty ? 'program ini' : nama} tanpa menghapus akunmu. Yang dihapus di program itu: pendaftaran, keanggotaan, '
                'riwayat hadir, poin, abstrak, koreksi poin, hadiah poin, foto dan berkas pendaftaran, jawaban formulir kabar beserta berkasnya, dan '
                'sertifikatmu. Profilmu (termasuk nomor HP, alamat, dan foto profil) dan hasil tryoutmu tetap sampai akun dihapus. Jejak tindakan pengurus tidak '
                'ikut dihapus; isinya hanya kode akun pengurus, bukan namamu.',
            tombol: OutlinedButton.icon(
              onPressed: _sibuk ? null : _keluarProgram,
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: Warna.salah),
              icon: const Icon(Icons.logout),
              label: const Text('Keluar dari program'),
            ),
          ),
          const SizedBox(height: Jarak.s5),
        ],
        _Blok(
          key: widget.kunciHapus,
          bahaya: true,
          judul: 'Hapus akun saya',
          judulStyle: tema.titleSmall,
          penjelasan:
              'Akun dan seluruh datamu dihapus permanen: profil, pendaftaran, riwayat hadir, poin, abstrak, koreksi poin, hadiah poin, foto profil, jawaban '
              'dan berkas pendaftaran, jawaban formulir kabar beserta berkasnya, sertifikat, dan hasil tryout. '
              'Yang tetap ada: rekaman kelas yang memuat dirimu (lihat "Minta rekaman diturunkan" di bawah), materi yang kamu tulis sebagai tentor dan '
              'soal bank yang kamu tulis, tanpa namamu (draf soal ikut terhapus), dan jejak tindakan pengurus.',
          catatan: widget.admin ? 'Akun admin tidak bisa dihapus dari sini. Hubungi pengelola portal bila akun ini memang perlu dihapus.' : null,
          tombol: FilledButton.icon(
            onPressed: hapusDinonaktifkan ? null : _hapusAkun,
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48), backgroundColor: Warna.salah, foregroundColor: Colors.white),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Hapus akun saya'),
          ),
        ),
        const SizedBox(height: Jarak.s5),
        _Blok(
          judul: 'Minta rekaman diturunkan',
          judulStyle: tema.titleSmall,
          penjelasan:
              'Rekaman kelas ada di Google Drive atau YouTube dan memuat wajah dan suara banyak orang, jadi tidak ikut terhapus saat kamu keluar dari '
              'program atau menghapus akun. Untuk memintanya diturunkan, hubungi panitia lewat halaman kontak di situs, sebutkan program dan '
              'pertemuan yang dimaksud. Portal belum punya tombol permintaan otomatis.',
          tombol: OutlinedButton.icon(
            onPressed: _bukaKontak,
            style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
            icon: const Icon(Icons.open_in_new),
            label: const Text('Buka halaman kontak'),
          ),
        ),
      ],
    );
  }
}

/// Satu aksi: judul, penjelasan, catatan opsional, dan tombol. [bahaya] membingkainya dengan warna nada bahaya, untuk
/// tindakan yang menghapus seluruh akun.
class _Blok extends StatelessWidget {
  const _Blok({super.key, required this.judul, this.judulStyle, required this.penjelasan, this.catatan, required this.tombol, this.bahaya = false});

  final String judul;
  final TextStyle? judulStyle;
  final String penjelasan;
  final String? catatan;
  final Widget tombol;
  final bool bahaya;

  @override
  Widget build(BuildContext context) {
    final isi = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          header: true,
          child: Text(judul, style: judulStyle?.copyWith(fontWeight: FontWeight.w700, color: bahaya ? Nada.bahaya.teks : Warna.tintaTua)),
        ),
        const SizedBox(height: 6),
        Text(penjelasan),
        if (catatan != null) ...[
          const SizedBox(height: Jarak.s2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(padding: EdgeInsets.only(top: 2), child: Icon(Icons.info_outline, size: 18, color: Warna.teksRedup)),
              const SizedBox(width: Jarak.s2),
              Expanded(
                child: Text(catatan!, style: const TextStyle(color: Warna.teksRedup, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ],
        const SizedBox(height: Jarak.s3),
        Align(alignment: Alignment.centerLeft, child: tombol),
      ],
    );
    if (!bahaya) return isi;
    return DecoratedBox(
      decoration: BoxDecoration(color: Nada.bahaya.latar, borderRadius: Sudut.rSedang, border: Border.all(color: Nada.bahaya.garis)),
      child: Padding(padding: const EdgeInsets.all(Jarak.s4), child: isi),
    );
  }
}
