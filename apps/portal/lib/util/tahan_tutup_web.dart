import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Satu objek yang sama untuk memasang dan melepas: `removeEventListener` membandingkan identitasnya.
final JSFunction _tanya = ((web.BeforeUnloadEvent e) {
  e.preventDefault();
  // Chrome dan Edge versi lama baru bertanya bila ini berisi. Teksnya tidak ditampilkan.
  e.returnValue = 'tahan';
}).toJS;

void tanyaSebelumTutup(bool tahan) =>
    tahan ? web.window.addEventListener('beforeunload', _tanya) : web.window.removeEventListener('beforeunload', _tanya);
