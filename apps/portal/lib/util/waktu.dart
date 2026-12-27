import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

/// Semua jadwal ditampilkan dan diisi dalam WIB (UTC+7), tanpa bergantung pada zona waktu perangkat.
const _wib = Duration(hours: 7);

DateTime keWib(DateTime t) => t.toUtc().add(_wib);

/// Gabungkan tanggal dan jam WIB menjadi waktu absolut.
DateTime dariWib(DateTime tanggal, TimeOfDay jam) =>
    DateTime.utc(tanggal.year, tanggal.month, tanggal.day, jam.hour, jam.minute).subtract(_wib);

String formatTanggalJam(DateTime t) => '${DateFormat('EEEE, d MMMM y, HH.mm', 'id_ID').format(keWib(t))} WIB';
String formatTanggal(DateTime t) => DateFormat('d MMMM y', 'id_ID').format(keWib(t));
String formatTanggalSingkat(DateTime t) => '${DateFormat('d MMM y, HH.mm', 'id_ID').format(keWib(t))} WIB';
String formatJam(DateTime t) => '${DateFormat('HH.mm', 'id_ID').format(keWib(t))} WIB';

/// Waktu hadir di pertemuan yang dimulai [mulai]: jamnya saja, atau beserta tanggalnya bila dicatat di hari lain (hadir manual bisa
/// menyusul berhari-hari sesudah kelasnya).
String formatHadir(DateTime waktu, DateTime? mulai) =>
    mulai != null && formatTanggal(waktu) != formatTanggal(mulai) ? formatTanggalSingkat(waktu) : formatJam(waktu);

/// Waktu WIB untuk sel CSV: "2027-03-01 08:00". Excel dan Google Sheets membacanya sebagai tanggal, jadi kolomnya bisa diurutkan
/// dan difilter. Judul kolomnya yang menyebut WIB.
String waktuCsv(DateTime t) => DateFormat('yyyy-MM-dd HH:mm', 'en_US').format(keWib(t));

/// Rentang waktu dengan satu "WIB" di akhir: "Senin, 1 Maret 2027, 08.00 sampai 10.00 WIB". Bila berakhir di hari lain (WIB),
/// tanggal akhirnya ikut ditulis.
String formatRentang(DateTime mulai, DateTime selesai) => _rentang('EEEE, d MMMM y', mulai, selesai);

/// Seperti [formatRentang] dengan bulan disingkat: "1 Mar 2027, 08.00 sampai 10.00 WIB".
String formatRentangSingkat(DateTime mulai, DateTime selesai) => _rentang('d MMM y', mulai, selesai);

/// Jam akhir dan "WIB" diikat spasi tak-putus supaya "WIB" tidak turun sendirian ke baris berikutnya di layar sempit.
String _rentang(String polaTanggal, DateTime mulai, DateTime selesai) {
  final a = keWib(mulai);
  final b = keWib(selesai);
  final lengkap = DateFormat('$polaTanggal, HH.mm', 'id_ID');
  final sehari = a.year == b.year && a.month == b.month && a.day == b.day;
  return '${lengkap.format(a)} sampai ${(sehari ? DateFormat('HH.mm', 'id_ID') : lengkap).format(b)}\u00a0WIB';
}

/// Contoh: "30 menit", "42,5 menit", "1 jam 15 menit".
String formatDurasi(int detik) {
  if (detik < 3600) {
    final menit = detik / 60;
    final teks = menit == menit.roundToDouble() ? '${menit.round()}' : menit.toStringAsFixed(1).replaceAll('.', ',');
    return '$teks menit';
  }
  final jam = detik ~/ 3600;
  final sisa = detik % 3600;
  return sisa == 0 ? '$jam jam' : '$jam jam ${formatDurasi(sisa)}';
}

/// Durasi subtes yang wajar: 1 sampai 240 menit, sama dengan batas menit pada bantuan "Tambah waktu".
bool durasiSubtesSah(int detik) => detik >= 60 && detik <= 240 * 60;

/// Detik dari menit yang diketik, mis. "42,5" atau "42.5"; null bila bukan angka seperti itu atau tidak [durasiSubtesSah].
/// "1.000" ditolak: bisa berarti satu menit, bisa seribu.
int? detikDariMenit(String teks) {
  final rapi = teks.trim();
  if (!RegExp(r'^\d{1,3}([.,]\d{1,2})?$').hasMatch(rapi)) return null;
  final detik = (double.parse(rapi.replaceAll(',', '.')) * 60).round();
  return durasiSubtesSah(detik) ? detik : null;
}

/// Kebalikan [detikDariMenit] untuk mengisi kolomnya: "42,5". Dua angka desimal cukup supaya detiknya kembali sama.
String menitDariDetik(int detik) => (detik / 60).toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '').replaceAll('.', ',');

/// Panjang jendela waktu. Mulai 24 jam ditulis dalam hari dan jam ("2 hari 3 jam", menitnya dibuang), selain itu seperti [formatDurasi].
String formatJendela(Duration d) {
  if (d.inHours < 24) return formatDurasi(d.inSeconds);
  final jam = d.inHours.remainder(24);
  return '${d.inDays} hari${jam == 0 ? '' : ' $jam jam'}';
}

/// Hitung mundur, contoh "1:05:09" atau "09:59".
String formatHitungMundur(Duration d) {
  if (d.isNegative) return '00:00';
  final jam = d.inHours;
  final menit = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final detik = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return jam > 0 ? '$jam:$menit:$detik' : '$menit:$detik';
}

String formatAngka(num n, {int desimal = 0}) => NumberFormat.decimalPatternDigits(locale: 'id_ID', decimalDigits: desimal).format(n);

/// Skor tryout: skor rata-rata dengan dua [desimal], skor subtes tanpa desimal. Berkoma dan tanpa titik ribuan ("689,79", "1000"),
/// karena hanya skor penuh yang empat angka dan "1.000" di sebelah "689,79" terbaca satu koma nol.
String formatSkor(num x, {int desimal = 0}) => x.toStringAsFixed(desimal).replaceAll('.', ',');
