import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Susun [ketikan] menjadi hh/bb/tttt: pemisah apa pun menjadi garis miring, dan angka yang berlebih pindah ke bagian
/// berikutnya, jadi papan ketik angka cukup mengetik 15082008. Garis miring tidak ditambahkan sebelum angka berikutnya
/// diketik, supaya bisa dihapus dari belakang.
String susunTanggalKetik(String ketikan) {
  final bagian = ketikan.replaceAll(RegExp('[^0-9]+'), '/').replaceFirst(RegExp('^/'), '').split('/');
  for (var i = 0; i < bagian.length && i < 2; i++) {
    if (bagian[i].length <= 2) continue;
    final lebih = bagian[i].substring(2);
    bagian[i] = bagian[i].substring(0, 2);
    if (i + 1 < bagian.length) {
      bagian[i + 1] = lebih + bagian[i + 1];
    } else {
      bagian.add(lebih);
    }
  }
  if (bagian.length > 2) bagian[2] = bagian[2].substring(0, math.min(4, bagian[2].length));
  return bagian.take(3).join('/');
}

/// Tanggal dari ketikan hari, bulan, lalu tahun empat angka. Null bila bentuknya lain atau tanggalnya tidak ada.
DateTime? uraiTanggalKetik(String? ketikan) {
  final m = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(susunTanggalKetik(ketikan ?? ''));
  if (m == null) return null;
  final hari = int.parse(m[1]!);
  final bulan = int.parse(m[2]!);
  final t = DateTime(int.parse(m[3]!), bulan, hari);
  return t.day == hari && t.month == bulan ? t : null;
}

class _PenyusunTanggal extends TextInputFormatter {
  const _PenyusunTanggal();

  @override
  TextEditingValue formatEditUpdate(TextEditingValue lama, TextEditingValue baru) {
    final teks = susunTanggalKetik(baru.text);
    final kursor = baru.selection.isValid ? baru.selection.extentOffset : baru.text.length;
    // Garis miring yang ditambahkan di kiri kursor ikut menggesernya.
    final letak = math.min(susunTanggalKetik(baru.text.substring(0, kursor)).length, teks.length);
    return TextEditingValue(text: teks, selection: TextSelection.collapsed(offset: letak));
  }
}

/// Kalender dialog Tanggal lahir. Isiannya selalu hh/bb/tttt, disusun selagi diketik ([susunTanggalKetik]) karena papan ketik
/// angka di ponsel tidak punya garis miring; kepala dialognya menyebut tahun, yang tidak ada di bentuk bawaan.
class KalenderTanggalLahir extends GregorianCalendarDelegate {
  const KalenderTanggalLahir({this.tahunIni});

  /// Tahun `currentDate` dialognya.
  final int? tahunIni;

  /// Selama belum ada tanggal, mode kalender membuka bulan hari ini, yang di luar batas tahun lahir. Yang dibuka 17 tahun sebelumnya.
  @override
  DateTime getMonth(int year, int month) => year == tahunIni ? DateTime(year - 17) : super.getMonth(year, month);

  @override
  String formatCompactDate(DateTime date, MaterialLocalizations localizations) => DateFormat('dd/MM/y').format(date);

  @override
  DateTime? parseCompactDate(String? inputString, MaterialLocalizations localizations) => uraiTanggalKetik(inputString);

  @override
  List<TextInputFormatter> keyboardInputFormatters(MaterialLocalizations localizations) => const [_PenyusunTanggal()];

  @override
  String formatMediumDate(DateTime date, MaterialLocalizations localizations) => DateFormat('d MMM y', 'id_ID').format(date);
}
