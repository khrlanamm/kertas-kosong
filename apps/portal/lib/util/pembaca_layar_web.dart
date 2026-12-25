import 'dart:ui_web' as ui_web;

/// Mengganti label tombol pembaca layar. Boleh dipanggil kapan saja; tombol yang sudah tampil ikut diperbarui.
void aturLabelPembacaLayar(String label) => ui_web.accessibilityPlaceholderMessage = label;
