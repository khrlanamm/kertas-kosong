import 'package:flutter_test/flutter_test.dart';
import 'package:portal/util/saring.dart';

void main() {
  test('normalCari merapikan spasi dan huruf', () {
    expect(normalCari('  Teknik   Sipil '), 'teknik sipil');
  });

  test('huruf beraksen dibaca sebagai huruf dasarnya, juga bila aksennya tanda tersendiri', () {
    expect(normalCari('Jos\u00e9 \u00c1lvarez \u00d1and\u00fa'), 'jose alvarez nandu');
    expect(normalCari('Jose\u0301 A\u0301lvarez N\u0303andu\u0301'), 'jose alvarez nandu');
    expect(normalCari('Stra\u00dfe \u0141\u00f3d\u017a \u0130zmir'), 'strasse lodz izmir');
    expect(cocokCari(['Jos\u00e9'], 'jose'), isTrue);
    expect(cocokCari(['Jose'], 'jos\u00e9'), isTrue);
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
