import 'package:web/web.dart' as web;

String get agenPengguna => web.window.navigator.userAgent;

/// Judul tab.
void aturJudulPeramban(String judul) => web.document.title = judul;
