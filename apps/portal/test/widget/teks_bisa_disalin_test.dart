import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// SelectableText di web dikirim ke pohon semantik sebagai kotak teks mati tanpa nama, jadi isinya tidak terbaca pembaca
// layar. `semanticsLabel` berisi teks yang sama menggantinya dengan teks biasa; menyalin dengan tetikus dan sentuhan tetap bisa.

void main() {
  test('setiap SelectableText di lib punya semanticsLabel, dan versi rich tidak dipakai', () {
    final pemakaian = RegExp(r'(?<![A-Za-z0-9_])SelectableText(\.rich)?\(');
    var jumlah = 0;
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final isi = f.readAsLinesSync().where((b) => !b.trimLeft().startsWith('//')).join('\n');
      for (final m in pemakaian.allMatches(isi)) {
        jumlah++;
        expect(m.group(1), isNull, reason: '${f.path}: SelectableText.rich tidak bisa diberi teks yang sama; pakai Text.rich');
        // Argumen widget ini: sampai tanda kurung penutupnya.
        var dalam = 1;
        var i = m.end;
        while (dalam > 0 && i < isi.length) {
          if (isi[i] == '(') dalam++;
          if (isi[i] == ')') dalam--;
          i++;
        }
        expect(isi.substring(m.end, i), contains('semanticsLabel:'), reason: f.path);
      }
    }
    expect(jumlah, greaterThanOrEqualTo(6));
  });
}
