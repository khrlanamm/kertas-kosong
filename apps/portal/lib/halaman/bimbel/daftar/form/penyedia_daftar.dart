import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_anggota.dart';
import '../../../../data/bimbel/model_program.dart';
import '../../../../data/bimbel/providers_bimbel.dart';
import '../../../../data/bimbel/providers_kabar.dart' show pendaftaranKabarSayaProvider;
import '../../../../data/model.dart' show Pendaftar, StatusPendaftar;
import '../../../../data/providers.dart' show AkunIni, authProvider, penggunaProvider, tandaiGalatPertama;
import '../../../../layanan/bimbel/galat_bimbel.dart';
import '../../../../util/profil.dart' show labelJenjang, teksJenjang;
import '../../../../util/waktu.dart';
import '../../../../widget/bimbel/bersama/provider_bersama.dart' show sekarangMenitProvider;

// Penyedia data dan pembantu murni untuk halaman pendaftaran (daftar program, daftar peran, halaman program, formulir).

Duration? _tanpaUlang(int percobaan, Object galat) => null;

/// Pendaftaran akun yang sedang masuk di satu program (`program/{pid}/pendaftar/{uid}`); null bila belum mendaftar atau
/// belum masuk. Berlaku juga untuk seminar (jalurnya sama). Layar yang menampilkan isinya membacanya lewat [AkunIni.akunIni].
final pendaftarSayaProvider = StreamProvider.family<PendaftarProgram?, String>((ref, pid) async* {
  final user = await ref.watch(authProvider.future);
  if (user == null) {
    yield null;
    return;
  }
  yield* tandaiGalatPertama(ref.watch(repoBimbelProvider).pantauPendaftarSaya(pid, user.uid), uid: user.uid);
}, retry: _tanpaUlang);

/// Galat yang berarti "program ini tidak ada untukmu": rules menolak membaca program draf atau yang sedang dihapus.
bool programTakTerbaca(Object galat) => GalatBimbel.dari(galat).kode == 'permission-denied';

/// Keadaan pendaftaran satu peran di satu program.
enum KeadaanPeran { belumDiatur, belumBuka, dibuka, ditutup, penuh }

/// Keadaan pendaftaran [peran] di [program] pada [sekarang] (jam server). Jendela waktu didahulukan; `penuh` hanya bila
/// jendela sedang dibuka dan penghitung (menunggu + diterima) sudah mencapai kuota. Peran tanpa jenjang yang diterima, dan
/// peran bimbel tanpa kuota (di seminar kuota kosong berarti tanpa batas), belum dibuka bagi pendaftar baru.
///
/// [baru] false untuk yang sudah mendaftar: ia hanya mengikuti periodenya. Kuota tidak membatasinya, karena kursinya sudah ikut
/// terhitung (sama dengan server).
KeadaanPeran keadaanPeran(ProgramBimbel program, PeranProgram peran, DateTime sekarang, {bool baru = true}) {
  final aturan = program.aturan(peran);
  final status = aturan.status(sekarang);
  final belumLengkap = aturan.jenjang.isEmpty || (program.bimbel && aturan.kuota < Kontrak.batasKuotaMin);
  if (baru && belumLengkap && status != StatusPendaftaran.ditutup) return KeadaanPeran.belumDiatur;
  return switch (status) {
    StatusPendaftaran.belumDiatur => KeadaanPeran.belumDiatur,
    StatusPendaftaran.belumBuka => KeadaanPeran.belumBuka,
    StatusPendaftaran.ditutup => KeadaanPeran.ditutup,
    StatusPendaftaran.dibuka => baru && aturan.penuh(program.penghitung.untuk(peran)) ? KeadaanPeran.penuh : KeadaanPeran.dibuka,
  };
}

/// Kalimat ramah untuk keadaan pendaftaran satu peran.
String teksKeadaanPeran(ProgramBimbel program, PeranProgram peran, DateTime sekarang, {bool baru = true}) {
  final aturan = program.aturan(peran);
  return switch (keadaanPeran(program, peran, sekarang, baru: baru)) {
    KeadaanPeran.belumDiatur => 'Belum dibuka.',
    KeadaanPeran.belumBuka => 'Belum dibuka. Pendaftaran dibuka ${formatTanggalSingkat(aturan.buka!)}.',
    KeadaanPeran.dibuka => 'Dibuka sampai ${formatTanggalSingkat(aturan.tutup!)}.',
    KeadaanPeran.ditutup => 'Pendaftaran sudah ditutup.',
    KeadaanPeran.penuh => 'Kuota sudah penuh.',
  };
}

/// "Untuk: Siswa SMA, Gap Year." Kosong bila panitia belum memilih jenjang.
String teksUntukJenjang(ProgramBimbel program, PeranProgram peran) {
  final jenjang = program.aturan(peran).jenjang;
  return jenjang.isEmpty ? '' : 'Untuk: ${teksJenjang(jenjang)}.';
}

/// Kenapa orang berstatus [jenjang] tidak bisa mendaftar, atau null bila boleh. Daftar jenjang kosong bukan alasan di sini:
/// itu "belum dibuka" ([keadaanPeran]). Hanya berlaku bagi pendaftar baru.
String? alasanJenjang(ProgramBimbel program, PeranProgram peran, String jenjang) {
  final aturan = program.aturan(peran);
  if (aturan.jenjang.isEmpty || aturan.menerima(jenjang)) return null;
  final apa = program.bimbel ? 'Pendaftaran ${peran.label.toLowerCase()}' : 'Seminar ini';
  return '$apa hanya untuk ${teksJenjang(aturan.jenjang)}. Status di profilmu: ${labelJenjang[jenjang] ?? 'belum diisi'}.';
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

/// Yang terbaru lebih dulu menurut tanggal dibuat.
int _terbaru(ProgramBimbel a, ProgramBimbel b) {
  final nol = DateTime.fromMillisecondsSinceEpoch(0);
  return (b.dibuat ?? nol).compareTo(a.dibuat ?? nol);
}

/// Program bimbel yang terbit dan masih berjalan: yang didaftar sendiri ([milik], id program) lebih dulu, lalu yang terbaru. Program
/// uji coba hanya muncul bagi admin ([sertakanUji]) dan orang yang mendaftar di sana; penguji membukanya lewat tautan pendaftaran
/// langsung supaya pendaftar asli tidak tersasar ke sana.
List<ProgramBimbel> programBimbelTerbuka(List<ProgramBimbel> semua, DateTime sekarang, {bool sertakanUji = false, Set<String> milik = const {}}) {
  final hasil = [for (final p in semua) if (p.bimbel && p.terbit && p.aktif(sekarang) && (sertakanUji || !p.uji || milik.contains(p.id))) p];
  hasil.sort((a, b) {
    final sendiri = milik.contains(a.id);
    return sendiri == milik.contains(b.id) ? _terbaru(a, b) : (sendiri ? -1 : 1);
  });
  return hasil;
}

/// Program bimbel yang sudah berakhir dan pernah diikuti sendiri (pendaftarannya diterima), yang terbaru lebih dulu.
List<ProgramBimbel> programPernahDiikuti(List<ProgramBimbel> semua, List<Pendaftar> milik, DateTime sekarang) {
  final diterima = {for (final d in milik) if (d.status == StatusPendaftar.diterima) d.programId};
  return [for (final p in semua) if (p.bimbel && p.sudahBerakhir(sekarang) && diterima.contains(p.id)) p]..sort(_terbaru);
}

/// Seminar terbit yang absennya sedang dibuka pada [sekarang], yang absennya paling cepat ditutup lebih dulu. Seminar uji
/// coba hanya muncul bagi admin ([sertakanUji]) dan yang sudah mendaftar di sana ([milik], id program).
List<ProgramBimbel> seminarAbsenDibuka(List<ProgramBimbel> semua, DateTime sekarang, {bool sertakanUji = false, Set<String> milik = const {}}) {
  final hasil = [
    for (final p in semua)
      if (!p.bimbel && p.terbit && p.absenSeminarTerbukaPada(sekarang) && (sertakanUji || !p.uji || milik.contains(p.id))) p,
  ];
  hasil.sort((a, b) => a.absenSampai!.compareTo(b.absenSampai!));
  return hasil;
}

/// Satu seminar di beranda: programnya, dan status pendaftaran sendiri (null bila belum mendaftar).
typedef SeminarRumah = ({ProgramBimbel program, StatusPendaftar? status});

/// Seminar untuk beranda (A-171). Dari program terbit yang masih berjalan: yang sudah didaftar selalu ikut, apa pun statusnya
/// (termasuk seminar uji coba), dan yang belum didaftar hanya bila pendaftarannya dibuka, akan dibuka, atau penuh; seminar uji
/// coba hanya bagi admin ([sertakanUji]). Seminar yang sudah ditandai selesai ikut hanya bagi pesertanya yang tercatat hadir,
/// karena sertifikat dan surveinya justru dibuka sesudah acara (A-199). Urutannya: milik sendiri yang masih berjalan, milik sendiri
/// yang selesai, lalu yang belum didaftar; di tiap kelompok yang terbaru lebih dulu.
List<SeminarRumah> seminarRumah(List<ProgramBimbel> semua, List<Pendaftar> milik, DateTime sekarang, {bool sertakanUji = false}) {
  final saya = {for (final d in milik) d.programId: d};
  bool tampil(ProgramBimbel p) {
    if (p.bimbel) return false;
    final d = saya[p.id];
    if (p.status == StatusProgram.selesai) return d != null && d.status == StatusPendaftar.diterima && d.sudahHadir;
    if (!p.terbit || !p.aktif(sekarang)) return false;
    if (d != null) return true;
    if (p.uji && !sertakanUji) return false;
    final keadaan = keadaanPeran(p, PeranProgram.peserta, sekarang);
    return keadaan != KeadaanPeran.belumDiatur && keadaan != KeadaanPeran.ditutup;
  }

  int kelompok(SeminarRumah s) => s.status == null ? 2 : (s.program.status == StatusProgram.selesai ? 1 : 0);
  final hasil = <SeminarRumah>[for (final p in semua) if (tampil(p)) (program: p, status: saya[p.id]?.status)];
  hasil.sort((a, b) => kelompok(a) != kelompok(b) ? kelompok(a).compareTo(kelompok(b)) : _terbaru(a.program, b.program));
  return hasil;
}

/// Isi bagian Seminar di beranda. [memuat]: pendaftaran sendiri belum datang, jadi daftarnya ditahan supaya seminar yang sudah
/// didaftar tidak sempat tertulis "dibuka". [galat]: pendaftaran sendiri gagal dimuat.
typedef KeadaanSeminarRumah = ({List<SeminarRumah> daftar, bool memuat, bool galat});

final seminarRumahProvider = Provider.autoDispose<KeadaanSeminarRumah>((ref) {
  const kosong = (daftar: <SeminarRumah>[], memuat: false, galat: false);
  final semua = ref.watch(programTerbitBimbelProvider).value;
  // Tanpa seminar tidak perlu membuka pendengar pendaftaran.
  if (semua == null || !semua.any((p) => !p.bimbel && (p.terbit || p.status == StatusProgram.selesai))) return kosong;
  final milik = ref.watch(pendaftaranKabarSayaProvider).akunIni;
  if (!milik.hasValue && !milik.hasError) return (daftar: const <SeminarRumah>[], memuat: true, galat: false);
  final sekarang = ref.watch(sekarangMenitProvider);
  final admin = ref.watch(penggunaProvider).value?.admin ?? false;
  return (daftar: seminarRumah(semua, milik.value ?? const [], sekarang, sertakanUji: admin), memuat: false, galat: milik.hasError);
});
