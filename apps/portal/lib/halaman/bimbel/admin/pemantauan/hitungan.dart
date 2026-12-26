import 'package:material_ui/material_ui.dart' show DateUtils;

import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_kelas.dart';
import '../../../../data/bimbel/model_presensi.dart';
import '../../../../data/bimbel/model_program.dart';
import '../../../../util/bimbel/peringkat.dart' show labelKelas, labelNama;
import '../../../../util/csv.dart';
import '../../../../util/waktu.dart';
import '../../../../widget/bimbel/bersama/komponen_umum.dart' show StatusTampil, pertemuanSelesai, statusTampil;
import '../pendaftar/saring.dart' show IdentitasPeserta;

// Hitungan kehadiran per pertemuan, urutan dan kelengkapan barisnya, dan isi dua berkas CSV pemantauan. Semua fungsi murni.

/// Hitungan satu pertemuan dari dokumen `absen`. [terpotong]: daftar sepanjang batas baca (300), jadi jumlah sebenarnya
/// bisa lebih banyak.
typedef Hitungan = ({int hadir, int lintas, int manual, bool terpotong});

Hitungan hitungKehadiran(List<Absen> daftar) => (
  hadir: daftar.length,
  lintas: daftar.where((a) => a.lintasKelas).length,
  manual: daftar.where((a) => a.manual).length,
  terpotong: daftar.length >= Kontrak.batasLimitDaftar300,
);

/// Seperti `barisCsv`, tetapi bilangan bulat ditulis apa adanya. `selCsv` memberi tanda petik pada sel yang diawali `-`
/// (pelindung rumus untuk teks dari pengguna), padahal angka negatif seperti koreksi poin `-5` bukan teks pengguna.
String barisCsvBerangka(Iterable<List<Object?>> baris) => baris.map((r) => r.map((v) => v is int ? '$v' : selCsv(v)).join(';')).join('\n');

/// Angka untuk tampilan: "12" atau "300+" bila terpotong.
String teksJumlah(int jumlah, {bool terpotong = false}) => terpotong ? '$jumlah+' : '$jumlah';

/// Pertemuan pernah dibuka absennya (sekarang terbuka atau sudah pernah dibuka).
bool absenPernahDibuka(Pertemuan p) => p.absenDibuka || p.bukaKe > 0;

/// [p] mulai pada tanggal yang sama dengan [sekarang] menurut WIB.
bool mulaiHariIni(Pertemuan p, DateTime sekarang) => p.mulai != null && DateUtils.isSameDay(keWib(p.mulai!), keWib(sekarang));

/// Urut menurut angka-angka [kunci], lalu mapel menurut urutan [program], lalu kelas.
List<Pertemuan> _urutkan(List<Pertemuan> daftar, ProgramBimbel program, List<int> Function(Pertemuan p) kunci) {
  final mapel = {for (final (i, m) in program.mapel.indexed) m.id: i};
  final angka = {for (final p in daftar) p.id: [...kunci(p), mapel[p.mapel] ?? mapel.length]};
  return [...daftar]..sort((a, b) {
    for (final (i, x) in angka[a.id]!.indexed) {
      final c = x.compareTo(angka[b.id]![i]);
      if (c != 0) return c;
    }
    return a.kelas.compareTo(b.kelas);
  });
}

/// Urutan baris Pemantauan: yang sedang berlangsung atau absennya terbuka, sisanya yang mulai hari ini menurut jam, yang akan datang
/// dari yang terdekat, yang sudah lewat dari yang terbaru, lalu yang belum dijadwalkan menurut fase (A-215).
List<Pertemuan> urutkanPemantauan(List<Pertemuan> daftar, ProgramBimbel program, DateTime sekarang) => _urutkan(daftar, program, (p) {
  final mulai = p.mulai?.millisecondsSinceEpoch ?? 0;
  return switch (statusTampil(p, sekarang)) {
    StatusTampil.belumDijadwalkan => [4, p.fase],
    StatusTampil.berlangsung || StatusTampil.absenTerbuka => [0, mulai],
    _ when mulaiHariIni(p, sekarang) => [1, mulai],
    StatusTampil.terjadwal => [2, mulai],
    StatusTampil.selesai => [3, -mulai],
  };
});

/// Urutan di berkas CSV: menurut waktu mulai, yang belum dijadwalkan di bawah menurut fase. Tidak bergantung pada jam mengunduh.
List<Pertemuan> urutkanWaktu(List<Pertemuan> daftar, ProgramBimbel program) =>
    _urutkan(daftar, program, (p) => p.terjadwal ? [0, p.mulai!.millisecondsSinceEpoch] : [1, p.fase]);

/// Yang belum ada di [p], supaya panitia tahu siapa yang perlu diingatkan. Meet hanya dibutuhkan sampai kelasnya selesai; rekaman dan
/// absen baru ditagih sesudahnya. [adaMeet]: id pertemuan yang tautan Meet-nya terisi, null bila belum terbaca atau tidak dibutuhkan
/// lagi. [rekamanDiturunkan]: rekaman program ini sudah dihapus otomatis, jadi tidak ditagih.
List<String> kurangPertemuan(Pertemuan p, {required Set<String>? adaMeet, required DateTime sekarang, bool rekamanDiturunkan = false}) {
  if (!p.terjadwal) return const [];
  if (!pertemuanSelesai(p, sekarang)) return [if (adaMeet != null && !adaMeet.contains(p.id)) 'Meet belum ada'];
  return [if (!p.adaRekaman && !rekamanDiturunkan) 'Rekaman belum ada', if (!absenPernahDibuka(p)) 'Absen belum pernah dibuka'];
}

/// Judul baris, mis. "Kelas A · Penalaran Umum · Fase 1".
String namaBaris(ProgramBimbel program, Pertemuan p) => 'Kelas ${p.kelas} · ${program.namaMapel(p.mapel)} · Fase ${p.fase}';

/// Jadwal ringkas, atau "Belum dijadwalkan".
String teksJadwal(Pertemuan p) {
  final mulai = p.mulai;
  if (mulai == null) return 'Belum dijadwalkan';
  final selesai = p.selesai;
  return selesai == null ? formatTanggalSingkat(mulai) : formatRentangSingkat(mulai, selesai);
}

/// CSV satu baris per pertemuan. [hitungan] memuat hitungan yang sudah dibaca; pertemuan yang belum dibaca dikosongkan.
String csvPertemuan(ProgramBimbel program, List<Pertemuan> daftar, Map<String, Hitungan> hitungan, DateTime sekarang) {
  final kepala = ['Kelas', 'Mapel', 'Fase', 'Judul', 'Mulai (WIB)', 'Selesai (WIB)', 'Status', 'Absen pernah dibuka', 'Hadir', 'Lintas kelas', 'Manual'];
  final baris = <List<Object?>>[];
  for (final p in daftar) {
    final h = hitungan[p.id];
    baris.add([
      p.kelas,
      program.namaMapel(p.mapel),
      p.fase,
      p.judul,
      p.mulai == null ? '' : waktuCsv(p.mulai!),
      p.selesai == null ? '' : waktuCsv(p.selesai!),
      statusTampil(p, sekarang).label,
      absenPernahDibuka(p) ? 'Ya' : 'Tidak',
      h == null ? '' : teksJumlah(h.hadir, terpotong: h.terpotong),
      h?.lintas,
      h?.manual,
    ]);
  }
  return barisCsvBerangka([kepala, ...baris]);
}

/// CSV kehadiran per peserta per pertemuan. [absen] per id pertemuan; [namaPapan] dari `skor` (nama tampil sesuai program), yang tidak
/// ada di sana tampil "(tanpa nama)". Yang tidak ada di [identitas] tidak punya pendaftaran yang terbaca: tiga kolom pengenalnya
/// kosong. Urutan: pertemuan menurut [daftar], lalu waktu absen, lalu nama (nama lengkap bila ada).
String csvKehadiranPeserta(
  ProgramBimbel program,
  List<Pertemuan> daftar,
  Map<String, List<Absen>> absen, {
  required Map<String, String> namaPapan,
  required Map<String, IdentitasPeserta> identitas,
}) {
  final kepala = [
    'Kelas pertemuan',
    'Mapel',
    'Fase',
    'Nama lengkap',
    'Email',
    'Sekolah atau kampus',
    'Nama di papan',
    'Kelas peserta',
    'Lintas kelas',
    'Cara hadir',
    'Waktu hadir (WIB)',
    'Poin dasar',
    'Poin bonus',
  ];
  String nama(String uid) => (identitas[uid]?.nama ?? labelNama(namaPapan[uid] ?? '')).toLowerCase();
  final baris = <List<Object?>>[];
  for (final p in daftar) {
    final isi = [...?absen[p.id]]
      ..sort((a, b) {
        final c = (a.waktu?.millisecondsSinceEpoch ?? 0).compareTo(b.waktu?.millisecondsSinceEpoch ?? 0);
        return c != 0 ? c : nama(a.uid).compareTo(nama(b.uid));
      });
    for (final a in isi) {
      final id = identitas[a.uid];
      baris.add([
        p.kelas,
        program.namaMapel(p.mapel),
        p.fase,
        id?.nama,
        id?.email,
        id?.instansi,
        labelNama(namaPapan[a.uid] ?? ''),
        labelKelas(a.kelasAsal),
        a.lintasKelas ? 'Ya' : 'Tidak',
        // Catatan absen kelas tidak menyimpan mana yang dipakai (CSV hadir seminar bisa membedakannya).
        a.manual ? 'Dicatat panitia' : 'QR atau kode',
        a.waktu == null ? '' : waktuCsv(a.waktu!),
        a.poinDasar,
        a.poinBonus,
      ]);
    }
  }
  return barisCsvBerangka([kepala, ...baris]);
}
