import 'package:material_ui/material_ui.dart';

/// Permintaan berpindah ke langkah lain editor (nama langkah seperti `kesiapan_ui.dart`: `info`, `struktur`, ...), dan bila
/// ada, ke [bagian] di dalamnya (mis. tab peran `tentor` di Pendaftaran). Langkah tidak tahu cara editor berpindah, jadi
/// permintaan dikirim naik lewat pohon widget; editor mendengarkannya dengan
/// `NotificationListener<PindahLangkahNotification>`. Di luar editor permintaan ini diabaikan.
class PindahLangkahNotification extends Notification {
  const PindahLangkahNotification(this.langkah, {this.bagian});

  final String langkah;
  final String? bagian;
}
