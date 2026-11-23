import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_kelas.dart';
import '../../../../data/bimbel/model_presensi.dart';
import '../../../../data/bimbel/model_program.dart';
import '../../../../util/bimbel/peringkat.dart' show labelKelas, labelNama;
import '../../../../util/csv.dart';
import '../../../../util/waktu.dart';

// Hitungan kehadiran per pertemuan dan isi dua berkas CSV pemantauan. Semua fungsi murni.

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

/// Judul baris, mis. "Kelas A · Penalaran Umum · Fase 1".
String namaBaris(ProgramBimbel program, Pertemuan p) => 'Kelas ${p.kelas} · ${program.namaMapel(p.mapel)} · Fase ${p.fase}';

/// Jadwal ringkas, atau "Belum dijadwalkan".
String teksJadwal(Pertemuan p) {
  final mulai = p.mulai;
  if (mulai == null) return 'Belum dijadwalkan';
  final selesai = p.selesai;
  return selesai == null ? formatTanggalSingkat(mulai) : '${formatTanggalSingkat(mulai)} sampai ${formatJam(selesai)}';
}

/// CSV satu baris per pertemuan. [hitungan] memuat hitungan yang sudah dibaca; pertemuan yang belum dibaca dikosongkan.
String csvPertemuan(ProgramBimbel program, List<Pertemuan> daftar, Map<String, Hitungan> hitungan, DateTime sekarang) {
  final kepala = ['Kelas', 'Mapel', 'Fase', 'Judul', 'Mulai', 'Selesai', 'Status', 'Absen pernah dibuka', 'Hadir', 'Lintas kelas', 'Manual'];
  final baris = <List<Object?>>[];
  for (final p in daftar) {
    final h = hitungan[p.id];
    baris.add([
      p.kelas,
      program.namaMapel(p.mapel),
      p.fase,
      p.judul,
      p.mulai == null ? '' : formatTanggalSingkat(p.mulai!),
      p.selesai == null ? '' : formatTanggalSingkat(p.selesai!),
      p.status(sekarang).label,
      absenPernahDibuka(p) ? 'Ya' : 'Tidak',
      h == null ? '' : teksJumlah(h.hadir, terpotong: h.terpotong),
      h?.lintas,
      h?.manual,
    ]);
  }
  return barisCsvBerangka([kepala, ...baris]);
}

/// CSV kehadiran per peserta per pertemuan. [absen] per id pertemuan; [namaPerUid] dari `skor` (nama tampil sesuai program;
/// peserta tanpa skor tampil "(tanpa nama)"). Urutan: pertemuan menurut [daftar], lalu waktu absen, lalu nama.
String csvKehadiranPeserta(ProgramBimbel program, List<Pertemuan> daftar, Map<String, List<Absen>> absen, Map<String, String> namaPerUid) {
  final kepala = ['Kelas pertemuan', 'Mapel', 'Fase', 'Nama', 'Kelas peserta', 'Lintas kelas', 'Cara hadir', 'Waktu hadir', 'Poin dasar', 'Bonus'];
  final baris = <List<Object?>>[];
  for (final p in daftar) {
    final isi = [...?absen[p.id]]
      ..sort((a, b) {
        final c = (a.waktu?.millisecondsSinceEpoch ?? 0).compareTo(b.waktu?.millisecondsSinceEpoch ?? 0);
        return c != 0 ? c : labelNama(namaPerUid[a.uid] ?? '').compareTo(labelNama(namaPerUid[b.uid] ?? ''));
      });
    for (final a in isi) {
      baris.add([
        p.kelas,
        program.namaMapel(p.mapel),
        p.fase,
        labelNama(namaPerUid[a.uid] ?? ''),
        labelKelas(a.kelasAsal),
        a.lintasKelas ? 'Ya' : 'Tidak',
        a.manual ? 'Dicatat panitia' : 'Kode',
        a.waktu == null ? '' : formatTanggalSingkat(a.waktu!),
        a.poinDasar,
        a.poinBonus,
      ]);
    }
  }
  return barisCsvBerangka([kepala, ...baris]);
}
