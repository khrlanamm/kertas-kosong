import 'package:flutter_test/flutter_test.dart';
import 'package:portal/util/saring.dart';

void main() {
  test('normalCari merapikan spasi dan huruf', () {
    expect(normalCari('  Teknik   Sipil '), 'teknik sipil');
  });

  test('cocokCari: setiap kata harus muncul di salah satu kolom', () {
    expect(cocokCari(['Bimbel Ayo Kuliah', 'Bandung'], 'ayo  bandung'), isTrue);
    expect(cocokCari(['Bimbel Ayo Kuliah', 'Bandung'], 'ayo jakarta'), isFalse);
    expect(cocokCari(['Bimbel', null], ''), isTrue);
    expect(cocokCari([null], 'x'), isFalse);
  });

  test('tanda kutip diabaikan: papan ketik iPhone mengirim kutip melengkung', () {
    expect(cocokCari(["Nur'aini Jum'at"], 'nur’aini'), isTrue);
    expect(cocokCari(['Nur’aini'], "nur'aini"), isTrue);
    expect(cocokCari(["Nur'aini"], 'nuraini'), isTrue);
  });
}
