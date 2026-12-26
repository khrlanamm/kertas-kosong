import 'dart:async';

import 'package:portal/widget/konten.dart';

/// Dijalankan `flutter test` untuk setiap berkas tes. Isi [Konten] diunduh belakangan di portal; di sini sudah tersedia sejak awal, kecuali
/// tes mengubahnya lewat `Konten.aturPemuat`.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  await Konten.siapkan();
  await testMain();
}
