import 'package:material_ui/material_ui.dart';

/// Permintaan berpindah ke langkah lain editor (nama langkah seperti `kesiapan_ui.dart`: `info`, `struktur`, ...).
/// Langkah Jadwal tidak tahu cara editor berpindah, jadi permintaan dikirim naik lewat pohon widget; editor
/// mendengarkannya dengan `NotificationListener<PindahLangkahNotification>`.
class PindahLangkahNotification extends Notification {
  const PindahLangkahNotification(this.langkah);

  final String langkah;
}
