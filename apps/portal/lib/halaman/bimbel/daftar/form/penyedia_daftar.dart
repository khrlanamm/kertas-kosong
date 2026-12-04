import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/bimbel/model_anggota.dart';
import '../../../../data/bimbel/model_program.dart';
import '../../../../data/bimbel/providers_bimbel.dart';
import '../../../../data/model.dart' show JenisProgram;
import '../../../../data/providers.dart' show authProvider, pendaftaranSayaProvider;
import '../../../../layanan/bimbel/galat_bimbel.dart';
import '../../../../util/waktu.dart';

// Penyedia data dan pembantu murni untuk halaman pendaftaran (daftar program, daftar peran, halaman program, formulir).

Duration? _tanpaUlang(int percobaan, Object galat) => null;

/// Pendaftaran akun yang sedang masuk di satu program (`program/{pid}/pendaftar/{uid}`); null bila belum mendaftar atau
/// belum masuk. Berlaku juga untuk seminar (jalurnya sama).
final pendaftarSayaProvider = StreamProvider.family<PendaftarProgram?, String>((ref, pid) async* {
  final user = await ref.watch(authProvider.future);
  if (user == null) {
    yield null;
    return;
  }
  yield* ref.watch(repoBimbelProvider).pantauPendaftarSaya(pid, user.uid);
}, retry: _tanpaUlang);

/// Foto formal dari pendaftaran bimbel sebelumnya yang bisa dipakai lagi (`fotoDari`, A-127).
typedef FotoLama = ({String programId, String judul});

/// Pendaftaran bimbel lain milik akun ini yang punya foto formal, yang paling baru; null bila tidak ada atau tidak terbaca.
/// Daftar program diambil dari kueri collection-group `pendaftar` milik sendiri (`pendaftaranSayaProvider`), lalu dokumen
/// pendaftar tiap program dibaca dengan model baru. Galat apa pun berarti pilihan ini tidak ditampilkan; server tetap
/// memeriksa ulang berkasnya.
final fotoLamaProvider = FutureProvider.autoDispose.family<FotoLama?, String>((ref, pidSekarang) async {
  try {
    final user = await ref.watch(authProvider.future);
    if (user == null) return null;
    final semua = await ref.watch(pendaftaranSayaProvider.future);
    final repo = ref.watch(repoBimbelProvider);
    final calon = <PendaftarProgram>[];
    for (final id in {for (final p in semua) if (p.programId.isNotEmpty && p.programId != pidSekarang) p.programId}) {
      try {
        final d = await repo.ambilPendaftarSaya(id, user.uid);
        if (d != null && d.jenis == JenisProgram.bimbel && d.adaFoto) calon.add(d);
      } catch (_) {
        // Program yang tidak terbaca dilewati.
      }
    }
    if (calon.isEmpty) return null;
    calon.sort((a, b) => (b.dibuat?.millisecondsSinceEpoch ?? 0).compareTo(a.dibuat?.millisecondsSinceEpoch ?? 0));
    final pilih = calon.first;
    var judul = '';
    try {
      judul = (await repo.ambilProgram(pilih.programId))?.judul ?? '';
    } catch (_) {
      // Program lama bisa tidak terbaca lagi (draf atau sedang dihapus); fotonya tetap boleh dipakai.
    }
    return (programId: pilih.programId, judul: judul);
  } catch (_) {
    return null;
  }
}, retry: _tanpaUlang);

/// Galat yang berarti "program ini tidak ada untukmu": rules menolak membaca program draf atau yang sedang dihapus.
bool programTakTerbaca(Object galat) => GalatBimbel.dari(galat).kode == 'permission-denied';

/// Keadaan pendaftaran satu peran di satu program.
enum KeadaanPeran { belumDiatur, belumBuka, dibuka, ditutup, penuh }

/// Keadaan pendaftaran [peran] di [program] pada [sekarang] (jam server). Jendela waktu didahulukan; `penuh` hanya bila
/// jendela sedang dibuka dan penghitung (menunggu + diterima) sudah mencapai kuota.
KeadaanPeran keadaanPeran(ProgramBimbel program, PeranProgram peran, DateTime sekarang) {
  final aturan = program.aturan(peran);
  return switch (aturan.status(sekarang)) {
    StatusPendaftaran.belumDiatur => KeadaanPeran.belumDiatur,
    StatusPendaftaran.belumBuka => KeadaanPeran.belumBuka,
    StatusPendaftaran.ditutup => KeadaanPeran.ditutup,
    StatusPendaftaran.dibuka => aturan.penuh(program.penghitung.untuk(peran)) ? KeadaanPeran.penuh : KeadaanPeran.dibuka,
  };
}

/// Kalimat ramah untuk keadaan pendaftaran satu peran.
String teksKeadaanPeran(ProgramBimbel program, PeranProgram peran, DateTime sekarang) {
  final aturan = program.aturan(peran);
  return switch (keadaanPeran(program, peran, sekarang)) {
    KeadaanPeran.belumDiatur => 'Belum dibuka.',
    KeadaanPeran.belumBuka => 'Belum dibuka. Pendaftaran dibuka ${formatTanggalSingkat(aturan.buka!)}.',
    KeadaanPeran.dibuka => 'Dibuka sampai ${formatTanggalSingkat(aturan.tutup!)}.',
    KeadaanPeran.ditutup => 'Pendaftaran sudah ditutup.',
    KeadaanPeran.penuh => 'Kuota sudah penuh.',
  };
}

/// Teks kuota, mis. "Kuota 200 orang, tersisa 197". Kosong bila kuota belum diatur.
String teksKuota(ProgramBimbel program, PeranProgram peran) {
  final kuota = program.aturan(peran).kuota;
  if (kuota <= 0) return '';
  final sisa = (kuota - program.penghitung.untuk(peran)).clamp(0, kuota);
  return 'Kuota $kuota orang, tersisa $sisa.';
}

/// Rentang tanggal seluruh fase, mis. "1 Maret 2027 sampai 11 April 2027"; kosong bila fase belum diatur.
String rentangFase(List<Fase> fase) {
  if (fase.isEmpty) return '';
  final a = fase.first.awal;
  final b = fase.last.akhir;
  if (a == null || b == null) return '';
  return '${formatTanggal(a)} sampai ${formatTanggal(b)}';
}

/// Ringkasan struktur, mis. "2 kelas, 7 mapel, 3 fase".
String ringkasanStruktur(ProgramBimbel program) {
  final bagian = [
    if (program.kelas.isNotEmpty) '${program.kelas.length} kelas',
    if (program.mapel.isNotEmpty) '${program.mapel.length} mapel',
    if (program.fase.isNotEmpty) '${program.fase.length} fase',
  ];
  return bagian.join(', ');
}

/// Program bimbel yang terbit dan masih berjalan, yang terbaru lebih dulu. Program uji coba hanya muncul bagi admin
/// ([sertakanUji]); penguji membukanya lewat tautan pendaftaran langsung supaya pendaftar asli tidak tersasar ke sana.
List<ProgramBimbel> programBimbelTerbuka(List<ProgramBimbel> semua, DateTime sekarang, {bool sertakanUji = false}) {
  final hasil = [for (final p in semua) if (p.bimbel && p.terbit && p.aktif(sekarang) && (sertakanUji || !p.uji)) p];
  final nol = DateTime.fromMillisecondsSinceEpoch(0);
  hasil.sort((a, b) => (b.dibuat ?? nol).compareTo(a.dibuat ?? nol));
  return hasil;
}

/// Seminar terbit yang absennya sedang dibuka pada [sekarang], yang absennya paling cepat ditutup lebih dulu. Seminar uji
/// coba hanya muncul bagi admin ([sertakanUji]).
List<ProgramBimbel> seminarAbsenDibuka(List<ProgramBimbel> semua, DateTime sekarang, {bool sertakanUji = false}) {
  final hasil = [for (final p in semua) if (!p.bimbel && p.terbit && p.absenSeminarTerbukaPada(sekarang) && (sertakanUji || !p.uji)) p];
  hasil.sort((a, b) => a.absenSampai!.compareTo(b.absenSampai!));
  return hasil;
}
