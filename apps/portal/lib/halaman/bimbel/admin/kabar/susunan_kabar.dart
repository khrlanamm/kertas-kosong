import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_kabar.dart';
import '../../../../data/bimbel/model_program.dart' show PeranProgram;
import '../../../../data/model.dart' show Sesi;
import '../../../../layanan/bimbel/hasil_fungsi.dart';
import '../../../../util/bimbel/kabar.dart' show tabelPeringkatMarkdown, ukuranBerkasTeks;
import '../../../../util/bimbel/validasi.dart' show namaTampil;
import '../../../../util/csv.dart' show nomorUntukCsv;
import '../../../../util/peringkat_tryout.dart';
import '../../../../util/waktu.dart';

// Susunan editor kabar admin: id pertanyaan dan opsi baru, batas pembangun formulir, baris CSV hasil, dan tabel peringkat
// tryout. Semuanya murni supaya bisa dites tanpa widget.

/// Opsi siap pakai "Ya/Tidak".
const List<OpsiKabar> opsiYaTidak = [OpsiKabar(id: 'ya', label: 'Ya'), OpsiKabar(id: 'tidak', label: 'Tidak')];

/// Opsi siap pakai "Ya/Mungkin/Tidak" (rekomendasi atau minat ikut lagi).
const List<OpsiKabar> opsiYaMungkinTidak = [
  OpsiKabar(id: 'ya', label: 'Ya'),
  OpsiKabar(id: 'mungkin', label: 'Mungkin'),
  OpsiKabar(id: 'tidak', label: 'Tidak'),
];

/// Opsi siap pakai "Skala 1-5" untuk penilaian. Id tetap `skala1` sampai `skala5` (nilai 1 sampai 5) supaya rata-rata di
/// hasil tetap benar walau label opsinya diubah.
const List<OpsiKabar> opsiSkala5 = [
  OpsiKabar(id: 'skala1', label: '1 - Sangat kurang'),
  OpsiKabar(id: 'skala2', label: '2 - Kurang'),
  OpsiKabar(id: 'skala3', label: '3 - Cukup'),
  OpsiKabar(id: 'skala4', label: '4 - Baik'),
  OpsiKabar(id: 'skala5', label: '5 - Sangat baik'),
];

/// [p] menjadi pertanyaan pilihan tunggal dengan opsi [opsiSkala5] (jenis lain diubah ke pilihan lebih dulu).
PertanyaanKabar jadikanSkala5(PertanyaanKabar p) => gantiJenisPertanyaan(p, JenisPertanyaan.pilihan).salin(banyak: false, opsi: opsiSkala5);

/// Nilai 1 sampai 5 per id opsi bila [p] pertanyaan Skala 1-5: pilihan tunggal yang id opsinya tepat [opsiSkala5] menurut
/// urutan (labelnya boleh diubah). Null bila bukan.
Map<String, int>? nilaiSkala5(PertanyaanKabar p) {
  if (p.jenis != JenisPertanyaan.pilihan || p.banyak || p.opsi.length != opsiSkala5.length) return null;
  for (var i = 0; i < opsiSkala5.length; i++) {
    if (p.opsi[i].id != opsiSkala5[i].id) return null;
  }
  return {for (var i = 0; i < opsiSkala5.length; i++) opsiSkala5[i].id: i + 1};
}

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
    s.kelas.isNotEmpty && s.peran.isNotEmpty && !s.peran.contains(Kontrak.peranPeserta) ? 'Filter kelas hanya berlaku untuk peserta.' : null;

/// Ringkasan sasaran untuk daftar kabar admin.
String ringkasSasaran(SasaranKabar s) {
  if (s.semua) return 'Semua anggota';
  final peran = s.peran.isEmpty ? 'Semua peran' : s.peran.map((p) => PeranProgram.dari(p).label).join(', ');
  return s.kelas.isEmpty ? peran : '$peran · Kelas ${s.kelas.join(', ')}';
}

/// Isian sebagai teks untuk tabel hasil: teks apa adanya, pilihan menjadi label opsinya, berkas menjadi nama dan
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

/// Isian untuk CSV: sama dengan [teksIsianKabar], dengan jawaban teks lewat [nomorUntukCsv].
String _selIsianKabar(PertanyaanKabar p, IsianKabar? isian) {
  final teks = isian?.teks;
  return teks == null ? teksIsianKabar(p, isian) : nomorUntukCsv(teks);
}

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
      for (final p in f.pertanyaan) _selIsianKabar(p, j.isian[p.id]),
    ],
];

/// Ringkasan satu pertanyaan pilihan tunggal di hasil formulir: banyak jawaban per opsi (urutan opsi), banyak orang yang
/// memilih salah satu opsi ([jumlah]), dan rata-rata untuk pertanyaan Skala 1-5 (null bila bukan skala atau belum dijawab).
typedef RingkasanPilihan = ({PertanyaanKabar pertanyaan, List<({OpsiKabar opsi, int jumlah})> hitungan, int jumlah, double? rataRata});

/// Ringkasan semua pertanyaan pilihan tunggal [f] dari jawaban yang dimuat [h]. Pilihan ganda, teks, dan berkas dilewati;
/// id opsi yang tidak dikenal tidak dihitung.
List<RingkasanPilihan> ringkasanPilihanKabar(FormulirKabar f, HasilKabar h) => [
  for (final p in f.pertanyaan)
    if (p.jenis == JenisPertanyaan.pilihan && !p.banyak) _ringkasPilihan(p, h),
];

RingkasanPilihan _ringkasPilihan(PertanyaanKabar p, HasilKabar h) {
  final hitung = {for (final o in p.opsi) o.id: 0};
  final skala = nilaiSkala5(p);
  var jumlah = 0;
  var total = 0;
  for (final j in h.jawaban) {
    final dipilih = (j.isian[p.id]?.pilihan ?? const <String>[]).where(hitung.containsKey).toSet();
    if (dipilih.isEmpty) continue;
    jumlah++;
    for (final id in dipilih) {
      hitung[id] = hitung[id]! + 1;
      total += skala?[id] ?? 0;
    }
  }
  return (
    pertanyaan: p,
    hitungan: [for (final o in p.opsi) (opsi: o, jumlah: hitung[o.id]!)],
    jumlah: jumlah,
    rataRata: skala == null || jumlah == 0 ? null : total / jumlah,
  );
}

/// "Rata-rata 4,3 dari 5 (27 jawaban)": satu angka di belakang koma desimal Indonesia.
String teksRataRataSkala(double rata, int jumlah) => 'Rata-rata ${rata.toStringAsFixed(1).replaceAll('.', ',')} dari 5 ($jumlah jawaban)';

/// Persen bulat [bagian] dari [total] (0 bila total 0), mis. "33%".
String teksPersen(int bagian, int total) => '${total == 0 ? 0 : (bagian * 100 / total).round()}%';

/// Nama berkas CSV hasil kabar: huruf dan angka judul, selain itu tanda hubung.
String namaCsvHasilKabar(String judul) {
  final aman = judul.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  return 'hasil-${aman.isEmpty ? 'formulir' : aman}.csv';
}

/// [jumlah] peringkat teratas dari [sesi] (yang sudah berskor saja), beserta peserta lain yang seri di batasnya.
List<({int peringkat, Sesi sesi})> peringkatTeratasTryout(Iterable<Sesi> sesi, int jumlah) =>
    teratasDenganSeri(peringkatSesiTryout(sesi.where((s) => s.skorRata != null)), jumlah < 1 ? 1 : jumlah, (p) => p.peringkat);

/// Judul tryout [judul], lalu tabel Markdown [peringkatTeratasTryout], dengan nama singkat.
String peringkatTryoutMarkdown(String judul, Iterable<Sesi> sesi, int jumlah) {
  final tabel = tabelPeringkatMarkdown([
    for (final (:peringkat, sesi: s) in peringkatTeratasTryout(sesi, jumlah))
      (
        peringkat: peringkat,
        nama: namaTampil(s.nama, Kontrak.tampilNamaSingkat).isEmpty ? 'Tanpa nama' : namaTampil(s.nama, Kontrak.tampilNamaSingkat),
        skor: formatSkor(s.skorRata!, desimal: 2),
      ),
  ]);
  return 'Peringkat $judul\n\n$tabel';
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
