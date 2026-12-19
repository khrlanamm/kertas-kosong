import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../../data/bimbel/model_program.dart';
import '../../halaman/bimbel/admin/pendaftar/saring.dart' show teksJawaban;
import '../../widget/ringkasan_profil.dart' show barisProfil;
import '../bimbel/penempatan.dart' show teksPilihanMapel;
import '../profil.dart' show instansi, labelJenisKelamin, labelJenjang;
import '../waktu.dart' show formatTanggalJam;
import 'data_pengguna.dart';

// Ekspor menu Pengguna (A-182): satu ZIP berisi `data-pengguna.xlsx` (lembar Pengguna dan Pendaftaran) dan folder `foto/`
// berisi Foto Profil terbaru. Kolom "File foto" merujuk jalur relatif berkas di folder itu (dengan HYPERLINK), jadi setelah
// ZIP diekstrak, foto bisa dibuka dari Excel. Semua di sini murni; byte foto diambil pemanggil.

/// Satu sel lembar kerja: teks biasa, atau tautan ke berkas relatif ([tautan] berisi jalurnya).
class SelXlsx {
  const SelXlsx(this.teks, {this.tautan});

  final String teks;
  final String? tautan;
}

/// Satu lembar kerja: nama (≤ 31 karakter), kepala kolom, dan baris.
class LembarXlsx {
  const LembarXlsx({required this.nama, required this.kepala, required this.baris});

  final String nama;
  final List<String> kepala;
  final List<List<SelXlsx>> baris;
}

/// Nama berkas foto di ZIP: `foto/0007_siti-aminah.jpg`. [no] = nomor baris di lembar Pengguna, jadi nama selalu unik.
String namaBerkasFotoEkspor(int no, String nama, String tipe) {
  var aman = nama.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  if (aman.length > 40) aman = aman.substring(0, 40).replaceAll(RegExp(r'-+$'), '');
  final ekstensi = switch (tipe) {
    'image/png' => 'png',
    'image/webp' => 'webp',
    _ => 'jpg',
  };
  return 'foto/${no.toString().padLeft(4, '0')}_${aman.isEmpty ? 'pengguna' : aman}.$ekstensi';
}

/// Nama berkas ZIP: `data-pengguna-2026-12-19.zip`.
String namaBerkasEksporPengguna(DateTime waktu) {
  String dua(int n) => n.toString().padLeft(2, '0');
  return 'data-pengguna-${waktu.year}-${dua(waktu.month)}-${dua(waktu.day)}.zip';
}

/// Kepala lembar Pengguna (urutan kolom tetap).
const List<String> kepalaLembarPengguna = [
  'No',
  'Nama',
  'Email',
  'Peran akun',
  'Nomor WhatsApp',
  'Instagram',
  'Jenis kelamin',
  'Tanggal lahir',
  'Tinggal di',
  'Alamat',
  'Status pendidikan',
  'Sekolah atau kampus',
  'Kelas',
  'Tahun lulus',
  'Minat jurusan dan kampus',
  'Kuliah S1',
  'Kuliah S2',
  'Pendaftaran',
  'File foto',
];

/// Kepala dasar lembar Pendaftaran; jawaban pertanyaan menyusul bila ekspor hanya satu program.
const List<String> kepalaLembarPendaftaran = [
  'No',
  'Nama',
  'Email',
  'Program',
  'Jenis',
  'Peran',
  'Status',
  'Kelas',
  'Pilihan mapel',
  'Mendaftar',
];

/// Susun dua lembar ekspor dari [baris] (sudah disaring) dengan [saringan] yang sama. [fileFoto] = uid ke jalur berkas foto
/// di ZIP (lihat [namaBerkasFotoEkspor]); akun tanpa foto tidak ada di peta. Bila saringan memilih satu program, lembar
/// Pendaftaran menambah satu kolom per pertanyaan pendaftaran peran itu (semua peran program, menurut urutan peran).
List<LembarXlsx> lembarEksporPengguna(List<BarisPengguna> baris, SaringanPengguna saringan, {Map<String, String> fileFoto = const {}}) {
  final pengguna = <List<SelXlsx>>[];
  final pendaftaran = <List<SelXlsx>>[];

  // Satu program dipilih: pertanyaan semua peran program itu, tanpa duplikat id.
  ProgramBimbel? satuProgram;
  if (saringan.programId != null) {
    for (final b in baris) {
      for (final d in b.pendaftaran) {
        if (d.programId == saringan.programId && d.program != null) satuProgram ??= d.program;
      }
    }
  }
  final pertanyaan = <String, Pertanyaan>{};
  if (satuProgram != null) {
    for (final peran in PeranProgram.values) {
      if (saringan.peran != null && saringan.peran != peran) continue;
      for (final q in satuProgram.aturan(peran).pertanyaan) {
        pertanyaan.putIfAbsent(q.id, () => q);
      }
    }
  }

  for (var i = 0; i < baris.length; i++) {
    final b = baris[i];
    final p = b.pengguna;
    final no = '${i + 1}';
    final nilai = {for (final r in barisProfil(p.isiProfil)) r.kunci: r.nilai};
    final daftar = saringan.pendaftaranTampil(b);
    final foto = fileFoto[p.uid];
    pengguna.add([
      SelXlsx(no),
      SelXlsx(p.nama),
      SelXlsx(p.email),
      SelXlsx(p.admin ? 'Admin' : 'Siswa'),
      SelXlsx(p.noHp),
      SelXlsx(p.instagram.isEmpty ? '' : '@${p.instagram}'),
      SelXlsx(labelJenisKelamin[p.jenisKelamin] ?? ''),
      SelXlsx(nilai['tanggalLahir'] ?? ''),
      SelXlsx(p.luarNegeri ? (nilai['negara'] ?? '') : 'Indonesia'),
      SelXlsx(nilai['alamat'] ?? ''),
      SelXlsx(labelJenjang[p.jenjang] ?? ''),
      SelXlsx(instansi(p.isiProfil)),
      SelXlsx(p.kelas),
      SelXlsx(p.tahunLulus),
      SelXlsx(nilai['minat'] ?? ''),
      SelXlsx(nilai['s1'] ?? ''),
      SelXlsx(nilai['s2'] ?? ''),
      SelXlsx(daftar.map((d) => d.ringkas).join('\n')),
      foto == null ? const SelXlsx('') : SelXlsx(foto, tautan: foto),
    ]);
    for (final d in daftar) {
      final x = d.pendaftar;
      final namaMapel = d.program?.namaMapel ?? (String id) => id;
      pendaftaran.add([
        SelXlsx(no),
        SelXlsx(p.nama),
        SelXlsx(p.email),
        SelXlsx(d.judul),
        SelXlsx(d.jenis.label),
        SelXlsx(d.peran.label),
        SelXlsx(d.status.label),
        SelXlsx(x.kelas ?? ''),
        SelXlsx(x.data.pilihanMapel.isEmpty ? '' : teksPilihanMapel(x.data.pilihanMapel, namaMapel)),
        SelXlsx(x.dibuat == null ? '' : formatTanggalJam(x.dibuat!)),
        if (satuProgram != null)
          for (final q in pertanyaan.values) SelXlsx(x.data.isian[q.id] == null ? '' : teksJawaban(x.data.isian[q.id]!, q)),
      ]);
    }
  }
  return [
    LembarXlsx(nama: 'Pengguna', kepala: kepalaLembarPengguna, baris: pengguna),
    LembarXlsx(
      nama: 'Pendaftaran',
      kepala: [...kepalaLembarPendaftaran, if (satuProgram != null) for (final q in pertanyaan.values) q.label],
      baris: pendaftaran,
    ),
  ];
}

// ---------------------------------------------------------------------------------------------------------------------------
// Penulis XLSX kecil (SpreadsheetML), tanpa paket tambahan: teks sebaris (`inlineStr`), kepala tebal, dan rumus HYPERLINK.

/// Huruf kolom Excel untuk indeks 0-based: 0 = A, 25 = Z, 26 = AA.
String hurufKolom(int i) {
  var n = i + 1;
  final b = StringBuffer();
  final huruf = <int>[];
  while (n > 0) {
    final sisa = (n - 1) % 26;
    huruf.add(65 + sisa);
    n = (n - 1) ~/ 26;
  }
  b.writeAll(huruf.reversed.map(String.fromCharCode));
  return b.toString();
}

/// Teks aman untuk XML: karakter kendali (selain tab dan baris baru) dibuang, lalu `& < > "` di-escape.
String _xml(String v) {
  final bersih = v.replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\uFFFE\uFFFF]'), '');
  return bersih.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');
}

/// Teks diawali `= + - @` ditulis apa adanya sebagai teks (bukan rumus), jadi aman dari injeksi rumus; Excel tidak
/// menafsirkan `inlineStr`.
String _sel(String ref, SelXlsx s, {bool tebal = false}) {
  final gaya = tebal ? ' s="1"' : '';
  final t = s.tautan;
  if (t != null) {
    final jalur = t.replaceAll('"', '');
    return '<c r="$ref" t="str"$gaya><f>${_xml('HYPERLINK("$jalur","$jalur")')}</f><v>${_xml(jalur)}</v></c>';
  }
  return '<c r="$ref" t="inlineStr"$gaya><is><t xml:space="preserve">${_xml(s.teks)}</t></is></c>';
}

String _lembar(LembarXlsx l) {
  final b = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
    ..write('<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">')
    ..write('<sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>')
    ..write('<sheetData>');
  void baris(int r, List<SelXlsx> isi, {bool tebal = false}) {
    b.write('<row r="$r">');
    for (var c = 0; c < isi.length; c++) {
      b.write(_sel('${hurufKolom(c)}$r', isi[c], tebal: tebal));
    }
    b.write('</row>');
  }

  baris(1, [for (final k in l.kepala) SelXlsx(k)], tebal: true);
  for (var i = 0; i < l.baris.length; i++) {
    baris(i + 2, l.baris[i]);
  }
  b.write('</sheetData>');
  if (l.kepala.isNotEmpty) b.write('<autoFilter ref="A1:${hurufKolom(l.kepala.length - 1)}${l.baris.length + 1}"/>');
  b.write('</worksheet>');
  return b.toString();
}

/// Byte berkas `.xlsx` berisi [lembar] (paling sedikit satu).
Uint8List buatXlsx(List<LembarXlsx> lembar) {
  final arsip = Archive();
  void tambah(String nama, String isi) {
    final byte = utf8.encode(isi);
    arsip.add(ArchiveFile(nama, byte.length, byte));
  }

  final n = lembar.length;
  tambah(
    '[Content_Types].xml',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '${[for (var i = 1; i <= n; i++) '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}'
        '</Types>',
  );
  tambah(
    '_rels/.rels',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>',
  );
  tambah(
    'xl/workbook.xml',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets>${[for (var i = 1; i <= n; i++) '<sheet name="${_xml(_namaLembar(lembar[i - 1].nama))}" sheetId="$i" r:id="rId$i"/>'].join()}</sheets>'
        '${_namaFilter(lembar)}'
        '</workbook>',
  );
  tambah(
    'xl/_rels/workbook.xml.rels',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '${[for (var i = 1; i <= n; i++) '<Relationship Id="rId$i" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$i.xml"/>'].join()}'
        '<Relationship Id="rId${n + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
        '</Relationships>',
  );
  tambah(
    'xl/styles.xml',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font></fonts>'
        '<fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>'
        '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
        '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
        '<cellXfs count="2"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/><xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/></cellXfs>'
        '</styleSheet>',
  );
  for (var i = 1; i <= n; i++) {
    tambah('xl/worksheets/sheet$i.xml', _lembar(lembar[i - 1]));
  }
  return ZipEncoder().encodeBytes(arsip);
}

/// Nama lembar sah Excel: tanpa `[]:*?/\`, paling panjang 31 karakter, tidak kosong.
String _namaLembar(String nama) {
  final aman = nama.replaceAll(RegExp(r'[\[\]:*?/\\]'), ' ').trim();
  final potong = aman.length > 31 ? aman.substring(0, 31) : aman;
  return potong.isEmpty ? 'Lembar' : potong;
}

/// Nama tersembunyi `_xlnm._FilterDatabase` per lembar supaya Excel mengenali autoFilter.
String _namaFilter(List<LembarXlsx> lembar) {
  final isi = <String>[];
  for (var i = 0; i < lembar.length; i++) {
    final l = lembar[i];
    if (l.kepala.isEmpty) continue;
    final nama = _namaLembar(l.nama).replaceAll("'", "''");
    isi.add('<definedName name="_xlnm._FilterDatabase" localSheetId="$i" hidden="1">${_xml("'$nama'!\$A\$1:\$${hurufKolom(l.kepala.length - 1)}\$${l.baris.length + 1}")}</definedName>');
  }
  return isi.isEmpty ? '' : '<definedNames>${isi.join()}</definedNames>';
}

/// ZIP ekspor: `data-pengguna.xlsx` dan [foto] (jalur di ZIP ke byte, mis. `foto/0001_siti.jpg`). Foto sudah termampatkan,
/// jadi disimpan tanpa kompresi ulang.
Uint8List zipEksporPengguna(Uint8List xlsx, Map<String, Uint8List> foto) {
  final arsip = Archive()..add(ArchiveFile.noCompress('data-pengguna.xlsx', xlsx.length, xlsx));
  for (final e in foto.entries) {
    arsip.add(ArchiveFile.noCompress(e.key, e.value.length, e.value));
  }
  return ZipEncoder().encodeBytes(arsip);
}
