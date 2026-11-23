import 'package:web/web.dart' as web;

/// User agent peramban (dipakai mendeteksi peramban dalam aplikasi).
String get agenPenggunaPeramban => web.window.navigator.userAgent;
