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

  test('angka pendek harus berdiri sendiri: "SMA 2" bukan "SMA 12"; angka panjang boleh sebagian', () {
    expect(cocokCari(['SMA Negeri 2 Gresik'], 'sma 2'), isTrue);
    expect(cocokCari(['SMAN2 Gresik'], 'gresik 2'), isTrue, reason: 'menempel pada huruf tetap utuh');
    expect(cocokCari(['SMA Negeri 12 Gresik'], 'sma 2'), isFalse);
    expect(cocokCari(['Angkatan 2027'], '2'), isFalse);
    expect(cocokCari(['Angkatan 2027'], '2027'), isTrue);
    expect(cocokCari(['P012'], '12'), isTrue, reason: 'nol di depan tidak dihitung');
    expect(cocokCari(['P0123456'], '1234'), isTrue);
  });

  test('nol di depan angka pendek diabaikan, juga di kata yang diketik (B7-t01)', () {
    expect(cocokCari(['SMAN 2 Gresik'], 'sman 02'), isTrue);
    expect(cocokCari(['SMAN 02 Gresik'], 'sman 002'), isTrue);
    expect(cocokCari(['SMAN 12 Gresik'], 'sman 02'), isFalse);
    expect(cocokCari(['Ruang 0'], 'ruang 00'), isTrue, reason: 'nol tetap nol');
    expect(cocokCari(['Ruang 10'], 'ruang 0'), isFalse);
    expect(cocokCari(['Budi'], '081', kontak: ['081234567822']), isTrue, reason: 'potongan nomor dicari seperti yang diketik');
    expect(cocokCari(['Budi'], '081', kontak: ['628123456782']), isFalse);
  });

  test('kontak hanya dicari dengan satu kata atau kata yang jelas kontak', () {
    bool cocok(String kueri) => cocokCari(['Budi Santoso', 'SMA Negeri 1 Gresik'], kueri, kontak: ['budi2009@gmail.com', '081234567822', 'budi_s']);
    expect(cocok('sma negeri 2 gresik'), isFalse, reason: 'angka 2 hanya ada di email dan nomornya');
    expect(cocok('ma 2'), isFalse);
    expect(cocok('budi gmail'), isFalse);
    expect(cocok('sma negeri 1 gresik'), isTrue);
    expect(cocok('gmail'), isTrue);
    expect(cocok('822'), isTrue);
    for (final kontak in ['budi2009', '@gmail.com', 'budi_s', '@budi_s', '0812']) {
      expect(cocok(kontak), isTrue, reason: kontak);
      expect(cocok('santoso $kontak'), isTrue, reason: 'bersama nama: $kontak');
      expect(cocok('siti $kontak'), isFalse, reason: 'semua kata harus cocok: $kontak');
    }
    expect(cocokCari(['Siti'], '@siti'), isFalse, reason: 'tanda @ hanya untuk kontak');
  });

  test('tanda kutip diabaikan: papan ketik iPhone mengirim kutip melengkung', () {
    expect(cocokCari(["Nur'aini Jum'at"], 'nur’aini'), isTrue);
    expect(cocokCari(['Nur’aini'], "nur'aini"), isTrue);
    expect(cocokCari(["Nur'aini"], 'nuraini'), isTrue);
  });
}
