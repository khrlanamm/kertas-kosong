import 'layar_nyala.dart';

/// Platform tanpa wake lock (uji unit, aplikasi non-web): tidak berbuat apa-apa.
LayarNyala buatLayarNyalaPlatform() => _LayarNyalaKosong();

class _LayarNyalaKosong implements LayarNyala {
  @override
  Future<bool> nyalakan() async => false;

  @override
  Future<void> matikan() async {}
}
