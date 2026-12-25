import 'package:flutter/foundation.dart' show visibleForTesting;

// Penerjemah pesan pemeriksa bentuk server (kontrak 8.13, A-210). `functions/src/bimbel/skema.ts` menolak masukan callable dengan teks
// untuk log dan tes, misalnya "masukan.perubahan.deskripsi: panjang harus 0..5000". Yang tampil di layar: kalimat dengan label isiannya.

/// Data ditolak server tanpa penjelasan yang bisa ditampilkan.
const String pesanDataTidakSesuai = 'Data yang dikirim tidak sesuai. Periksa lagi isiannya.';

/// Server tidak mengenal bentuk kirimannya, biasanya karena tab ini masih memakai portal versi lama.
const String pesanDataTidakDikenali = 'Data yang dikirim tidak dikenali server. Muat ulang halaman, lalu coba lagi.';

/// Bentuk pesan pemeriksa: `<jalur>: <aturan>`, jalur diawali huruf kecil. Sama dengan `pola` di
/// functions/test/fixtures/bimbel/vektor-pesan-skema.json, yang dijaga tes server.
final RegExp polaPesanSkema = RegExp(r'^([a-z]\w*)([.\[][^\s:]*)?: (.+)$');

final RegExp _tanpaJalurTidakDikenali = RegExp(r'^(?:Aksi tidak dikenal|Tindakan tidak dikenal|Parameter \w+ tidak valid)\.$');
final RegExp _rentangPoin = RegExp(r'^Poin (\w+) harus bilangan bulat (\d+) sampai (\d+)\.$');
final RegExp _kalimatUtuh = RegExp(r'^[A-Z].*\.$');
final RegExp _panjang = RegExp(r'^panjang harus (\d+)\.\.(\d+)$');
final RegExp _jumlah = RegExp(r'^jumlah harus (\d+)\.\.(\d+)$');
final RegExp _rentang = RegExp(r'^harus (-?\d+)\.\.(-?\d+)( karakter)?');
final RegExp _bukanNol = RegExp(r'^harus bilangan bulat tak nol, maksimal (\d+)$');

const Set<String> _aturanTidakDikenali = {'kunci tidak dikenal', 'aksi tidak dikenal', 'callable tidak dikenal'};

/// Server menghitung panjang teks dalam UTF-16; kolom isian menghitung satu emoji sebagai satu karakter.
const String _catatanEmoji = '(satu emoji bisa dihitung dua atau lebih)';

/// Label isian menurut jalur masukannya, sama dengan yang tampil di layar. `[]` = butir larik, `*` = peran atau id pertanyaan, `{1}` dan
/// `{2}` = nomor butir larik pertama dan kedua, `{peran}` = perannya. Kolom yang tidak ada di sini memakai [pesanDataTidakSesuai].
@visibleForTesting
const Map<String, String> labelKolomSkema = {
  'judul': 'Judul',
  'deskripsi': 'Deskripsi dan syarat',
  'waktuAcara': 'Waktu acara',
  'tempat': 'Tempat',
  'kuota': 'Kuota peserta',
  'kelas': 'Daftar kelas',
  'kelas[]': 'Id kelas {1}',
  'mapel': 'Daftar mapel',
  'mapel[].id': 'Id mapel {1}',
  'mapel[].nama': 'Nama mapel {1}',
  'mapel[].singkatan': 'Singkatan mapel {1}',
  'fase': 'Daftar fase',
  'fase[].nama': 'Nama fase {1}',
  'fase[].mulai': 'Tanggal mulai fase {1}',
  'fase[].selesai': 'Tanggal selesai fase {1}',
  'panduan.*': 'Panduan {peran}',
  'pendaftaran.*.info': 'Info untuk pendaftar {peran}',
  'pendaftaran.*.kuota': 'Kuota {peran}',
  'pendaftaran.*.pertanyaan[].label': 'Pertanyaan {peran} {1}',
  'pendaftaran.*.pertanyaan[].keterangan': 'Keterangan {peran} {1}',
  'pendaftaran.*.pertanyaan[].maks': 'Batas karakter pertanyaan {peran} {1}',
  'pendaftaran.*.pertanyaan[].opsi': 'Opsi pertanyaan {peran} {1}',
  'pendaftaran.*.pertanyaan[].opsi[].label': 'Opsi {2} pertanyaan {peran} {1}',
  'poin.hadir': 'Poin hadir',
  'poin.lintasKelas': 'Tambahan lintas kelas',
  'poin.bonusMaks': 'Bonus maksimal',
  'poin.kodeDetik': 'Pergantian kode QR (detik)',
  'poin.absenMenit': 'Lama absen terbuka (menit)',
  'poin.abstrak': 'Poin abstrak',
  'poin.abstrakHari': 'Masa abstrak (hari)',
  'sertifikat.templatNomor': 'Templat nomor',
  'pertemuan[].judul': 'Judul pertemuan',
  'mulaiFase1Baru': 'Mulai fase 1 baru',
  // Koreksi poin, abstrak, dan hadiah.
  'alasan': 'Alasan',
  'delta': 'Perubahan poin',
  'catatan': 'Catatan',
  'keterangan': 'Keterangan',
  'teks': 'Abstrak',
  'tautan': 'Tautan',
  // Kabar, pesan penerimaan, dan formulirnya. `isi` dipakai "Isi kabar" dan "Isi pesan".
  'isi': 'Isi',
  'labelKonfirmasi': 'Label tombol',
  'pertanyaan[].label': 'Pertanyaan {1}',
  'pertanyaan[].keterangan': 'Keterangan pertanyaan {1}',
  'pertanyaan[].maks': 'Batas karakter jawaban pertanyaan {1}',
  'pertanyaan[].opsi': 'Opsi pertanyaan {1}',
  'pertanyaan[].opsi[].label': 'Opsi {2} pertanyaan {1}',
  'isian.*.teks': 'Salah satu jawabanmu',
  // Sertifikat.
  'nomor': 'Nomor',
  'nama': 'Nama di sertifikat',
  'peranLabel': 'Peran di sertifikat',
  'terbit': 'Tanggal terbit',
  // Daftar dikirim per potongan dan hanya baris yang berubah, jadi nomor barisnya bukan urutan di layar.
  'daftar[].nomor': 'Nomor di salah satu baris',
  'daftar[].nama': 'Nama di salah satu baris',
  'daftar[].peranLabel': 'Peran di salah satu baris',
  'daftar[].keterangan': 'Keterangan di salah satu baris',
  'daftar[].url': 'Tautan di salah satu baris',
  'daftar[].poin': 'Poin di salah satu baris',
  'daftar[].catatan': 'Catatan di salah satu baris',
  'daftar[].bonus': 'Bonus di salah satu baris',
};

/// Kalimat untuk pemakai bila [pesan] berasal dari pemeriksa bentuk masukan server; null untuk pesan lain. Jalur kolomnya tidak pernah ikut.
String? pesanSkema(String pesan) {
  final p = pesan.trim();
  if (p == 'Masukan tidak valid.') return pesanDataTidakSesuai;
  if (_tanpaJalurTidakDikenali.hasMatch(p)) return pesanDataTidakDikenali;
  final poin = _rentangPoin.firstMatch(p);
  if (poin != null) return _kalimat(labelKolomSkema['poin.${poin[1]}'], 'harus ${poin[2]}..${poin[3]}');
  final m = polaPesanSkema.firstMatch(p);
  if (m == null) return null;
  final aturan = m[3]!;
  // Aturan yang sudah berupa kalimat, mis. "Waktu selesai harus setelah waktu mulai."
  if (_kalimatUtuh.hasMatch(aturan)) return aturan;
  if (_aturanTidakDikenali.contains(aturan)) return pesanDataTidakDikenali;
  return _kalimat(_label('${m[1]}${m[2] ?? ''}'), aturan);
}

final RegExp _pembungkus = RegExp(r'^(?:masukan|program)\.(?:perubahan\.)?(?:formulir\.)?');
final RegExp _bagianPeran = RegExp(r'^(pendaftaran|panduan)\.(\w+)');
final RegExp _bagianIsian = RegExp(r'^isian\.[^.]+');
final RegExp _indeks = RegExp(r'\[(\d+)\]');

/// Label isian untuk [jalur], mis. `masukan.perubahan.mapel[7].singkatan` = "Singkatan mapel 8"; null bila kolomnya tidak punya label.
String? _label(String jalur) {
  final kolom = jalur.replaceFirst(_pembungkus, '');
  final peran = _bagianPeran.firstMatch(kolom);
  final kunci = (peran == null ? kolom : kolom.replaceFirst(_bagianPeran, '${peran[1]}.*'))
      .replaceFirst(_bagianIsian, 'isian.*')
      .replaceAll(_indeks, '[]');
  final templat = labelKolomSkema[kunci];
  if (templat == null) return null;
  var label = peran == null ? templat : templat.replaceAll('{peran}', peran[2]!);
  final nomor = [for (final m in _indeks.allMatches(kolom)) int.parse(m[1]!) + 1];
  for (var i = 0; i < nomor.length; i++) {
    label = label.replaceAll('{${i + 1}}', '${nomor[i]}');
  }
  return label;
}

String _kalimat(String? label, String aturan) {
  if (label == null) return aturan == 'wajib' ? pesanDataTidakDikenali : pesanDataTidakSesuai;
  if (aturan == 'wajib') return '$label wajib diisi.';
  if (aturan == 'harus bilangan bulat') return '$label harus berupa angka bulat.';
  if (aturan == 'tanggal WIB tidak sah') return '$label belum berisi tanggal yang benar.';
  if (aturan == 'tautan tidak sah' || aturan == 'harus tautan https') return '$label harus berupa tautan https yang lengkap.';
  final panjang = _panjang.firstMatch(aturan);
  if (panjang != null) {
    return switch (panjang[1]) {
      '0' => '$label paling banyak ${panjang[2]} karakter $_catatanEmoji.',
      '1' => '$label wajib diisi, paling banyak ${panjang[2]} karakter $_catatanEmoji.',
      final min => '$label harus $min sampai ${panjang[2]} karakter $_catatanEmoji.',
    };
  }
  final jumlah = _jumlah.firstMatch(aturan);
  if (jumlah != null) return '$label harus berisi ${jumlah[1]} sampai ${jumlah[2]} butir.';
  final bukanNol = _bukanNol.firstMatch(aturan);
  if (bukanNol != null) return '$label harus angka bulat selain 0, paling banyak ${bukanNol[1]}.';
  final rentang = _rentang.firstMatch(aturan);
  if (rentang != null) return '$label harus ${rentang[1]} sampai ${rentang[2]}${rentang[3] ?? ''}.';
  return '$label tidak sesuai. Periksa lagi isiannya.';
}
