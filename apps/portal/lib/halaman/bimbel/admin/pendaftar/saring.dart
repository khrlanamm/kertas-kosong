// Pembantu murni langkah Pendaftar: menyaring, mengurutkan, menghitung, dan menyusun CSV. Tanpa Flutter dan tanpa jam.

import '../../../../data/bimbel/kontrak.dart' show Kontrak;
import '../../../../data/bimbel/model_anggota.dart';
import '../../../../data/bimbel/model_kabar.dart' show IsianKabar;
import '../../../../data/bimbel/model_program.dart';
import '../../../../data/model.dart' show StatusPendaftar;
import '../../../../util/bimbel/penempatan.dart' show teksPilihanMapel;
import '../../../../util/csv.dart';
import '../../../../util/profil.dart' show labelJenisKelamin, labelJenjang;
import '../../../../util/saring.dart' as umum;
import '../../../../util/waktu.dart';

/// Urutan daftar pendaftar.
enum UrutanPendaftar {
  terlama('Terlama dulu'),
  terbaru('Terbaru dulu'),
  nama('Nama A-Z');

  const UrutanPendaftar(this.label);

  final String label;
}

/// Nilai saringan kelas: semua kelas.
const String kelasSemua = 'semua';

/// Nilai saringan kelas: belum dibagi (kelas kosong, atau sudah tidak ada di program).
const String kelasBelumDibagi = '-';

/// Pendaftar ini belum punya kelas yang masih ada di program: kelasnya kosong, atau sudah dibuang dari struktur (A-212). Sama
/// dengan calon `bagiKelas` di server.
bool belumBerkelas(PendaftarProgram d, List<String> kelasProgram) => d.kelas == null || !kelasProgram.contains(d.kelas);

/// Peringatan saat pendaftar aktif sebanyak batas kueri. Kuerinya tidak berurutan, jadi yang tidak terbaca bukan yang terakhir
/// mendaftar.
final String pesanPendaftarTerpotong =
    'Program ini punya lebih dari ${Kontrak.kueriPendaftarAktif.limit} pendaftar. Sebagian orang tidak tampil di sini (tidak menurut urutan daftar), tidak ikut dicari, dan tidak ada di CSV.';

/// Cara melihat lagi yang ditolak (A-212): mereka keluar dari daftar utama, jadi hitungan, dialog Tolak, dan pesan sesudahnya
/// menyebut jalannya.
const String petunjukFilterDitolak = 'pilih filter Status "Tidak diterima"';

/// Kalimat terakhir setiap dialog Tolak.
const String penutupDialogTolak = 'Keputusan ini masih bisa diubah lagi: $petunjukFilterDitolak, lalu buka orangnya.';

/// Asal ringkas: sekolah atau kampus menurut jenjang; kosong bila tidak ada.
String sekolahAtauKampus(PendaftarProgram d) => d.data.instansi;

/// Kota pendaftar; kosong bila tidak ada.
String kotaPendaftar(PendaftarProgram d) => d.data.kota;

/// Pengenal satu peserta di layar dan CSV admin: nama lengkap, email, dan sekolah atau kampus (A-216). Nama di papan peringkat
/// ("Muhammad R.") bisa milik beberapa orang sekaligus.
typedef IdentitasPeserta = ({String nama, String email, String instansi});

/// Pengenal peserta menurut uid: yang diterima saja, atau dengan [semuaStatus] juga yang menunggu dan yang ditolak. Staf tidak ikut.
Map<String, IdentitasPeserta> identitasPeserta(Iterable<PendaftarProgram> pendaftar, {bool semuaStatus = false}) => {
  for (final d in pendaftar)
    if (d.peran == PeranProgram.peserta && (semuaStatus || d.diterima)) d.uid: (nama: d.nama, email: d.email, instansi: sekolahAtauKampus(d)),
};

/// Cocok dengan kata kunci [cari] pada nama, sekolah/kampus, atau email: tiap kata harus muncul, seperti pencarian lain di portal.
bool cocokCari(PendaftarProgram d, String cari) => umum.cocokCari([d.nama, sekolahAtauKampus(d)], cari, kontak: [d.email]);

/// Pendaftar peran [peran] (null = semua peran), disaring status, kelas, dan kata kunci, lalu diurutkan. [kelasProgram] = kelas yang
/// ada di program: dengan [kelasBelumDibagi], kelas di luar itu ikut dianggap belum dibagi ([belumBerkelas]).
List<PendaftarProgram> saringPendaftar(
  List<PendaftarProgram> semua, {
  PeranProgram? peran,
  StatusPendaftar? status,
  String kelas = kelasSemua,
  List<String>? kelasProgram,
  String cari = '',
  UrutanPendaftar urutan = UrutanPendaftar.terlama,
}) {
  final hasil = [
    for (final d in semua)
      if ((peran == null || d.peran == peran) &&
          (status == null || d.status == status) &&
          (kelas == kelasSemua || (kelas == kelasBelumDibagi ? d.kelas == null || (kelasProgram != null && belumBerkelas(d, kelasProgram)) : d.kelas == kelas)) &&
          cocokCari(d, cari))
        d,
  ];
  int waktu(PendaftarProgram d) => d.dibuat?.millisecondsSinceEpoch ?? 0;
  int uidDulu(PendaftarProgram a, PendaftarProgram b) => a.uid.compareTo(b.uid);
  hasil.sort(switch (urutan) {
    UrutanPendaftar.terlama => (a, b) => waktu(a) != waktu(b) ? waktu(a).compareTo(waktu(b)) : uidDulu(a, b),
    UrutanPendaftar.terbaru => (a, b) => waktu(a) != waktu(b) ? waktu(b).compareTo(waktu(a)) : uidDulu(a, b),
    UrutanPendaftar.nama => (a, b) {
      final c = a.nama.toLowerCase().compareTo(b.nama.toLowerCase());
      return c != 0 ? c : uidDulu(a, b);
    },
  });
  return hasil;
}

/// Hitungan per status dan pemakaian kuota (menunggu + diterima).
class HitunganPendaftar {
  const HitunganPendaftar({this.menunggu = 0, this.diterima = 0, this.ditolak = 0});

  final int menunggu;
  final int diterima;
  final int ditolak;

  int get total => menunggu + diterima + ditolak;

  /// Yang menghabiskan kuota (kontrak A-26).
  int get terpakai => menunggu + diterima;
}

HitunganPendaftar hitungPendaftar(Iterable<PendaftarProgram> daftar) {
  var m = 0, d = 0, t = 0;
  for (final p in daftar) {
    switch (p.status) {
      case StatusPendaftar.menunggu:
        m++;
      case StatusPendaftar.diterima:
        d++;
      case StatusPendaftar.ditolak:
        t++;
    }
  }
  return HitunganPendaftar(menunggu: m, diterima: d, ditolak: t);
}

/// Uid pendaftar `menunggu` berikutnya setelah [uid] menurut [urutan] (daftar uid sesuai tampilan), lalu dari awal.
/// Null bila tidak ada pendaftar menunggu lain. [statusDari] memberi status terkini satu uid.
String? menungguBerikutnya(List<String> urutan, String uid, StatusPendaftar? Function(String uid) statusDari) {
  final i = urutan.indexOf(uid);
  final setelah = i < 0 ? urutan : urutan.sublist(i + 1);
  final sebelum = i < 0 ? const <String>[] : urutan.sublist(0, i);
  for (final u in [...setelah, ...sebelum]) {
    if (u != uid && statusDari(u) == StatusPendaftar.menunggu) return u;
  }
  return null;
}

/// Satu jawaban sebagai teks: jawaban teks apa adanya, pilihan berupa label opsinya, unggahan berupa nama berkasnya.
String teksJawaban(IsianKabar j, Pertanyaan? q) =>
    j.teks ?? j.berkas?.nama ?? [for (final id in j.pilihan ?? const <String>[]) q?.opsi.where((o) => o.id == id).firstOrNull?.label ?? id].join(', ');

/// Satu kolom CSV: judul dan isinya untuk satu pendaftar.
typedef KolomCsv = ({String judul, String Function(PendaftarProgram d) isi});

KolomCsv _kolom(String judul, String Function(PendaftarProgram d) isi) => (judul: judul, isi: isi);

String _ya(bool? v) => v == null ? '' : (v ? 'Ya' : 'Tidak');

/// Satu isian riwayat kuliah (`s1` atau `s2`) dari salinan profil.
String _kuliah(PendaftarProgram d, String jenjang, String kunci) {
  final v = d.data.isiProfil[jenjang];
  return v is Map ? '${v[kunci] ?? ''}' : '';
}

/// Salinan profil saat mendaftar (A-181): kontak, domisili, dan pendidikan semua status (yang tidak berlaku kosong). Nomor yang
/// berlaku sekarang ada di ekspor menu Pengguna (A-182).
final List<KolomCsv> kolomProfilCsv = List.unmodifiable([
  _kolom('Nomor WhatsApp saat mendaftar', (d) => nomorUntukCsv(d.data.noHp)),
  _kolom('Instagram', (d) => d.data.instagram),
  _kolom('Jenis kelamin', (d) => labelJenisKelamin[d.data.jenisKelamin] ?? d.data.jenisKelamin),
  _kolom('Tanggal lahir', (d) => d.data.tanggalLahir),
  _kolom('Alamat', (d) => d.data.alamat),
  _kolom('Kabupaten atau kota', (d) => d.data.kota),
  _kolom('Provinsi', (d) => d.data.provinsi),
  _kolom('Kode pos', (d) => d.data.kodePos),
  _kolom('Negara', (d) => d.data.negara),
  _kolom('Kota di luar negeri', (d) => d.data.kotaLuar),
  _kolom('Status pendidikan', (d) => labelJenjang[d.data.jenjang] ?? d.data.jenjang),
  _kolom('Sekolah', (d) => d.data.sekolah),
  _kolom('Kelas sekolah', (d) => d.data.kelas),
  _kolom('Tahun lulus', (d) => d.data.tahunLulus),
  _kolom('Minat jurusan dan kampus', (d) => [for (final m in d.data.minat) [m.jurusan, m.kampus].where((e) => e.isNotEmpty).join(', ')].join(' | ')),
  for (final (jenjang, nama) in const [('s1', 'S1'), ('s2', 'S2')]) ...[
    _kolom('Kampus $nama', (d) => _kuliah(d, jenjang, 'kampus')),
    _kolom('Fakultas $nama', (d) => _kuliah(d, jenjang, 'fakultas')),
    _kolom('Program studi $nama', (d) => _kuliah(d, jenjang, 'prodi')),
    _kolom('Tahun masuk $nama', (d) => _kuliah(d, jenjang, 'tahunMasuk')),
  ],
]);

/// Isian staf, persetujuan, dan catatan panitia, menurut jenis program dan [peran].
List<KolomCsv> kolomPendaftaranCsv(ProgramBimbel program, PeranProgram peran) => [
  if (peran.staf) ...[
    _kolom('Mapel yang dipilih', (d) => teksPilihanMapel(d.data.pilihanMapel, program.namaMapel)),
    _kolom('Pengalaman mengajar', (d) => d.data.pengalaman),
    _kolom('Sanggup mengikuti program', (d) => _ya(d.data.kesanggupan)),
  ],
  if (program.bimbel) _kolom('Setuju rekaman kelas', (d) => _ya(d.data.setuju.rekaman)),
  if (program.bimbel && !peran.staf) _kolom('Setuju kontrak belajar', (d) => _ya(d.data.setuju.kontrak)),
  if (peran.staf) _kolom('Setuju tampil di tim pengajar', (d) => _ya(d.data.setuju.tampilTim)),
  _kolom('Izin orang tua atau wali', (d) => d.data.setuju.izinOrangTua ? 'Ya' : ''),
  _kolom('Versi kebijakan', (d) => d.data.setuju.versi),
  _kolom('Catatan untuk pendaftar', (d) => d.catatanAdmin),
];

/// Satu kolom per pertanyaan peran itu menurut urutan di program, lalu satu kolom per jawaban lama yang pertanyaannya sudah
/// dihapus (berjudul id-nya) supaya tidak ada isian yang tertinggal.
List<KolomCsv> kolomJawabanCsv(Iterable<PendaftarProgram> daftar, List<Pertanyaan> pertanyaan) {
  final dikenal = {for (final q in pertanyaan) q.id};
  final lama = <String>{for (final d in daftar) ...d.data.isian.keys.where((id) => !dikenal.contains(id))};
  String isi(PendaftarProgram d, String id, Pertanyaan? q) {
    final j = d.data.isian[id];
    if (j == null) return '';
    final teks = j.teks;
    return teks == null ? teksJawaban(j, q) : nomorUntukCsv(teks);
  }

  return [
    for (final q in pertanyaan) _kolom(q.label, (d) => isi(d, q.id, q)),
    for (final id in lama) _kolom('Jawaban lama ($id)', (d) => isi(d, id, null)),
  ];
}

/// Isi CSV daftar pendaftar satu peran: semua data pendaftaran dan jawaban, tanpa foto dan tanpa isi berkas unggahan
/// (hanya nama berkasnya). Memuat data pribadi; setiap sel lewat perlindungan rumus [selCsv].
String csvPendaftar(List<PendaftarProgram> daftar, {required ProgramBimbel program, required PeranProgram peran}) {
  final kolom = <KolomCsv>[
    _kolom('Nama', (d) => d.nama),
    _kolom('Email', (d) => d.email),
    _kolom('Peran', (d) => d.peran.label),
    _kolom('Status pendaftaran', (d) => d.status.label),
    if (program.bimbel) _kolom('Kelas bimbel', (d) => d.kelas ?? ''),
    _kolom('Sekolah atau kampus', sekolahAtauKampus),
    _kolom('Dibuat', (d) => d.dibuat == null ? '' : formatTanggalSingkat(d.dibuat!)),
    ...kolomProfilCsv,
    ...kolomPendaftaranCsv(program, peran),
    ...kolomJawabanCsv(daftar, program.aturan(peran).pertanyaan),
  ];
  return barisCsv([
    [for (final k in kolom) k.judul],
    for (final d in daftar) [for (final k in kolom) k.isi(d)],
  ]);
}

/// Nama berkas CSV yang aman: huruf kecil, angka, dan tanda hubung.
String namaBerkasCsv(String judul, String? peran) {
  String bersih(String s) => s.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  final dasar = bersih(judul);
  final belakang = peran == null ? '' : '-${bersih(peran)}';
  return 'pendaftar-${dasar.isEmpty ? 'program' : dasar}$belakang.csv'.toLowerCase();
}
