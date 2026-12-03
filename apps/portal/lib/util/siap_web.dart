import 'package:web/web.dart' as web;

/// Mengirim event ke `window`; didengar web/muat.js.
void kirimEventPeramban(String nama) {
  web.window.dispatchEvent(web.Event(nama));
}
