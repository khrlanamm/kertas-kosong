import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../widget/umum.dart' show pembungkusTanggal;
import '../widget_program.dart' show hurufJudulTanggalMaks;

/// Memilih satu tanggal kalender. Semua tanggal di sini adalah tanggal WIB yang diwakili `DateTime.utc(y, m, d)`
/// (sama dengan pembantu `jadwal_grid.dart`). Null bila dibatalkan. `bantuan` = judul pemilihnya, paling banyak
/// [hurufJudulTanggalMaks] huruf.
typedef PilihTanggal =
    Future<DateTime?> Function(
      BuildContext context, {
      required DateTime pertama,
      required DateTime terakhir,
      required DateTime awal,
      String? bantuan,
    });

/// Memilih satu jam (WIB, format 24 jam). Null bila dibatalkan.
typedef PilihJam = Future<TimeOfDay?> Function(BuildContext context, {required TimeOfDay awal, String? bantuan});

/// Pemilih tanggal dan jam. Dipisahkan sebagai provider supaya tes bisa menggantinya tanpa menyetir dial jam.
class PemilihWaktu {
  const PemilihWaktu({this.pilihTanggal = pilihTanggalBawaan, this.pilihJam = pilihJamBawaan});

  final PilihTanggal pilihTanggal;
  final PilihJam pilihJam;
}

final pemilihWaktuProvider = Provider<PemilihWaktu>((ref) => const PemilihWaktu());

DateTime _lokal(DateTime t) => DateTime(t.year, t.month, t.day);

/// Date picker Material yang dibatasi rentang [pertama]..[terakhir] (keduanya ikut).
Future<DateTime?> pilihTanggalBawaan(
  BuildContext context, {
  required DateTime pertama,
  required DateTime terakhir,
  required DateTime awal,
  String? bantuan,
}) async {
  assert(bantuan == null || bantuan.length <= hurufJudulTanggalMaks, 'Judul pemilih tanggal terpotong di desktop: "$bantuan"');
  final awalAman = awal.isBefore(pertama)
      ? pertama
      : awal.isAfter(terakhir)
      ? terakhir
      : awal;
  final t = await showDatePicker(
    context: context,
    initialDate: _lokal(awalAman),
    firstDate: _lokal(pertama),
    lastDate: _lokal(terakhir),
    helpText: bantuan,
    cancelText: 'Batal',
    confirmText: 'Pilih',
    builder: pembungkusTanggal,
  );
  return t == null ? null : DateTime.utc(t.year, t.month, t.day);
}

/// Time picker Material 24 jam.
Future<TimeOfDay?> pilihJamBawaan(BuildContext context, {required TimeOfDay awal, String? bantuan}) => showTimePicker(
  context: context,
  initialTime: awal,
  helpText: bantuan,
  cancelText: 'Batal',
  confirmText: 'Pilih',
  builder: (context, anak) => MediaQuery(
    data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
    child: anak!,
  ),
);
