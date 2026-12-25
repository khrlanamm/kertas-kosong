import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Isi versi.json langsung dari server, tanpa simpanan browser.
Future<String?> ambilBerkasVersi() async {
  final jawaban = await web.window.fetch('/versi.json'.toJS, web.RequestInit(cache: 'no-store')).toDart;
  return jawaban.ok ? (await jawaban.text().toDart).toDart : null;
}

void muatUlangHalaman() => web.window.location.reload();
