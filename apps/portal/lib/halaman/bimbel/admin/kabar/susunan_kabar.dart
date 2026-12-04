import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_kabar.dart';
import '../../../../data/bimbel/model_program.dart' show PeranProgram;
import '../../../../data/model.dart' show Sesi;
import '../../../../layanan/bimbel/hasil_fungsi.dart';
import '../../../../util/bimbel/kabar.dart' show tabelPeringkatMarkdown, ukuranBerkasTeks;
import '../../../../util/bimbel/validasi.dart' show namaTampil;
import '../../../../util/peringkat_tryout.dart';
import '../../../../util/waktu.dart';

// Susunan editor kabar admin: id pertanyaan dan opsi baru, batas pembangun formulir, baris CSV hasil, dan tabel peringkat
// tryout. Semuanya murni supaya bisa dites tanpa widget.

/// Opsi siap pakai "Ya/Tidak".
const List<OpsiKabar> opsiYaTidak = [OpsiKabar(id: 'ya', label: 'Ya'), OpsiKabar(id: 'tidak', label: 'Tidak')];

/// Id baru berpola `^[a-z0-9]{1,12}$` yang belum dipakai: [awalan] diikuti angka terkecil yang kosong.
String idBaruKabar(String awalan, Iterable<String> ada) {
  final terpakai = ada.toSet();
  var i = 1;
  while (terpakai.contains('$awalan$i')) {
    i++;
  }
  return '$awalan$i';
}

/// Masih boleh menambah pertanyaan (paling banyak [Kontrak.batasKabarPertanyaanMaks]).
bool bisaTambahPertanyaan(List<PertanyaanKabar> pertanyaan) => pertanyaan.length < Kontrak.batasKabarPertanyaanMaks;

/// Masih boleh menambah pertanyaan unggah berkas (paling banyak [Kontrak.batasKabarBerkasMaks]).
bool bisaTambahBerkas(List<PertanyaanKabar> pertanyaan) =>
    pertanyaan.where((p) => p.jenis == JenisPertanyaan.berkas).length < Kontrak.batasKabarBerkasMaks;

/// Pertanyaan baru berjenis [jenis] dengan id [id]: pilihan dimulai dengan opsi Ya/Tidak, teks dengan batas bawaan.
PertanyaanKabar pertanyaanBaru(String id, JenisPertanyaan jenis) => PertanyaanKabar(
  id: id,
  jenis: jenis,
  opsi: jenis == JenisPertanyaan.pilihan ? opsiYaTidak : const [],
  maks: jenis == JenisPertanyaan.teks ? Kontrak.batasKabarTeksBawaan : null,
);

/// Ganti jenis [p]: kunci yang tidak berlaku untuk jenis baru dibuang (opsi, banyak, maks), seperti `galatFormulirKabar`.
PertanyaanKabar gantiJenisPertanyaan(PertanyaanKabar p, JenisPertanyaan jenis) => PertanyaanKabar(
  id: p.id,
  label: p.label,
  keterangan: p.keterangan,
  jenis: jenis,
  wajib: p.wajib,
  banyak: jenis == JenisPertanyaan.pilihan && p.banyak,
  opsi: jenis == JenisPertanyaan.pilihan ? (p.opsi.isEmpty ? opsiYaTidak : p.opsi) : const [],
  maks: jenis == JenisPertanyaan.teks ? (p.maks ?? Kontrak.batasKabarTeksBawaan) : null,
  tampilJika: p.tampilJika,
);

/// Rapikan pertanyaan setelah urutan atau jenis berubah: syarat tampil yang rujukannya tidak lagi sah (bukan pertanyaan
/// pilihan sebelumnya yang tidak bersyarat, atau opsinya hilang) dibuang.
List<PertanyaanKabar> rapikanSyaratTampil(List<PertanyaanKabar> pertanyaan) {
  final hasil = <PertanyaanKabar>[];
  for (final p in pertanyaan) {
    final t = p.tampilJika;
    if (t == null) {
      hasil.add(p);
      continue;
    }
    final rujukan = hasil.where((q) => q.id == t.id).firstOrNull;
    final sah = rujukan != null && rujukan.jenis == JenisPertanyaan.pilihan && !rujukan.bersyarat && rujukan.opsi.any((o) => o.id == t.nilai);
    hasil.add(sah ? p : p.salin(hapusTampilJika: true));
  }
  return hasil;
}

/// Formulir yang dikirim: label, keterangan, dan label opsi dipangkas; syarat sertifikat tetap seperti tersimpan.
FormulirKabar formulirKirim(List<PertanyaanKabar> pertanyaan, {bool syaratSertifikat = false}) => FormulirKabar(
  syaratSertifikat: syaratSertifikat,
  pertanyaan: [
    for (final p in pertanyaan)
      p.salin(
        label: p.label.trim(),
        keterangan: p.keterangan.trim(),
        opsi: [for (final o in p.opsi) OpsiKabar(id: o.id, label: o.label.trim())],
      ),
  ],
);

/// Galat sasaran (sama dengan pemeriksaan silang server).
String? galatSasaranKabar(SasaranKabar s) =>
    s.kelas.isNotEmpty && s.peran.isNotEmpty && !s.peran.contains(Kontrak.peranPeserta) ? 'Saringan kelas hanya berlaku untuk peserta.' : null;

/// Ringkasan sasaran untuk daftar kabar admin.
String ringkasSasaran(SasaranKabar s) {
  if (s.semua) return 'Semua anggota';
  final peran = s.peran.isEmpty ? 'Semua peran' : s.peran.map((p) => PeranProgram.dari(p).label).join(', ');
  return s.kelas.isEmpty ? peran : '$peran · Kelas ${s.kelas.join(', ')}';
}

/// Isian sebagai teks untuk tabel hasil dan CSV: teks apa adanya, pilihan menjadi label opsinya, berkas menjadi nama dan
/// ukurannya.
String teksIsianKabar(PertanyaanKabar p, IsianKabar? isian) {
  if (isian == null) return '';
  final teks = isian.teks;
  if (teks != null) return teks;
  final pilihan = isian.pilihan;
  if (pilihan != null) {
    return [
      for (final id in pilihan) p.opsi.where((o) => o.id == id).firstOrNull?.label ?? id,
    ].join(', ');
  }
  final b = isian.berkas;
  return b == null ? '' : '${b.nama} (${ukuranBerkasTeks(b.ukuran)})';
}

/// Label peran untuk hasil (kosong bila tidak diketahui).
String labelPeranKabar(String? peran) => PeranProgram.dariTepat(peran)?.label ?? '';

/// Baris CSV hasil formulir: kepala lalu satu baris per jawaban (urutan seperti dari server).
List<List<Object?>> barisCsvHasilKabar(FormulirKabar f, HasilKabar h) => [
  ['Nama', 'Peran', 'Kelas', 'Dikirim', 'Diperbarui', for (final p in f.pertanyaan) p.label],
  for (final j in h.jawaban)
    [
      j.nama,
      labelPeranKabar(j.peran),
      j.kelas ?? '',
      j.dikirim == null ? '' : formatTanggalJam(j.dikirim!),
      j.diperbarui == null ? '' : formatTanggalJam(j.diperbarui!),
      for (final p in f.pertanyaan) teksIsianKabar(p, j.isian[p.id]),
    ],
];

/// Nama berkas CSV hasil kabar: huruf dan angka judul, selain itu tanda hubung.
String namaCsvHasilKabar(String judul) {
  final aman = judul.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  return 'hasil-${aman.isEmpty ? 'formulir' : aman}.csv';
}

/// Tabel Markdown [jumlah] peringkat teratas tryout dari [sesi] (yang sudah berskor saja), dengan nama singkat.
String peringkatTryoutMarkdown(Iterable<Sesi> sesi, int jumlah) {
  final berskor = urutkanSesiTryout(sesi.where((s) => s.skorRata != null)).take(jumlah < 1 ? 1 : jumlah).toList();
  return tabelPeringkatMarkdown([
    for (var i = 0; i < berskor.length; i++)
      (
        peringkat: i + 1,
        nama: namaTampil(berskor[i].nama, Kontrak.tampilNamaSingkat).isEmpty ? 'Tanpa nama' : namaTampil(berskor[i].nama, Kontrak.tampilNamaSingkat),
        skor: berskor[i].skorRata!.toStringAsFixed(2),
      ),
  ]);
}

/// Sisipkan [tambahan] ke [teks] pada posisi [kursor] (akhir teks bila di luar jangkauan), dipisah baris kosong.
({String teks, int kursor}) sisipkanBlok(String teks, int kursor, String tambahan) {
  final posisi = kursor < 0 || kursor > teks.length ? teks.length : kursor;
  final sebelum = teks.substring(0, posisi);
  final sesudah = teks.substring(posisi);
  final awal = sebelum.isEmpty || sebelum.endsWith('\n\n') ? '' : (sebelum.endsWith('\n') ? '\n' : '\n\n');
  final akhir = sesudah.isEmpty || sesudah.startsWith('\n\n') ? '' : (sesudah.startsWith('\n') ? '\n' : '\n\n');
  final baru = '$sebelum$awal$tambahan$akhir$sesudah';
  return (teks: baru, kursor: sebelum.length + awal.length + tambahan.length);
}
