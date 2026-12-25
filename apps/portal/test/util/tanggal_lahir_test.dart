import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/util/tanggal_lahir.dart';

import '../bimbel/daftar/bantu_daftar.dart' show siapkanLokal;

/// Tiru kolom isian: tiap huruf [aksi] diketik, '<' menghapus satu huruf di kiri kursor. Hasilnya teks dan letak kursor.
(String, int) _ketik(String aksi, {String awal = '', int? kursor}) {
  final penyusun = const KalenderTanggalLahir().keyboardInputFormatters(const DefaultMaterialLocalizations()).single;
  var nilai = TextEditingValue(text: awal, selection: TextSelection.collapsed(offset: kursor ?? awal.length));
  for (final a in aksi.split('')) {
    final k = nilai.selection.extentOffset;
    final baru = a == '<'
        ? (k == 0 ? nilai : TextEditingValue(text: nilai.text.replaceRange(k - 1, k, ''), selection: TextSelection.collapsed(offset: k - 1)))
        : TextEditingValue(text: nilai.text.replaceRange(k, k, a), selection: TextSelection.collapsed(offset: k + a.length));
    nilai = penyusun.formatEditUpdate(nilai, baru);
  }
  return (nilai.text, nilai.selection.extentOffset);
}

void main() {
  setUpAll(siapkanLokal);

  group('uraiTanggalKetik', () {
    for (final s in ['15/08/2008', '15-08-2008', '15.8.2008', '15 8 2008', '15082008', '15/8/2008', '15 / 08 / 2008', '15\u201308\u20132008']) {
      test('"$s" dibaca 15 Agustus 2008', () => expect(uraiTanggalKetik(s), DateTime(2008, 8, 15)));
    }

    for (final s in ['', '15/08/08', '31/02/2008', '29/02/2009', '1582008', '15 Agustus 2008', '15/13/2008', '0/8/2008', 'abc']) {
      test('"$s" ditolak', () => expect(uraiTanggalKetik(s), isNull));
    }

    test('tanggal kabisat', () => expect(uraiTanggalKetik('29/02/2008'), DateTime(2008, 2, 29)));
    test('null ditolak', () => expect(uraiTanggalKetik(null), isNull));
  });

  group('ketikan disusun menjadi hh/bb/tttt', () {
    for (final (nama, dapat, harap) in [
      ('angka saja', () => _ketik('15082008'), ('15/08/2008', 10)),
      ('garis miring sendiri, bulan satu angka', () => _ketik('15/8/2008'), ('15/8/2008', 9)),
      ('hari dan bulan satu angka', () => _ketik('1/8/2008'), ('1/8/2008', 8)),
      ('strip', () => _ketik('15-08-2008'), ('15/08/2008', 10)),
      ('hapus sampai habis', () => _ketik('<<<<<<<<<<', awal: '15/08/2008'), ('', 0)),
      ('salah lalu dibetulkan', () => _ketik('150820099<8'), ('15/08/2008', 10)),
      ('sisip 0 pada bulan', () => _ketik('0', awal: '15/8/2008', kursor: 3), ('15/08/2008', 4)),
      ('hapus garis miring', () => _ketik('<', awal: '15/08/2008', kursor: 3), ('15/08/2008', 2)),
      ('angka kesembilan diabaikan', () => _ketik('150820081'), ('15/08/2008', 10)),
    ]) {
      test(nama, () => expect(dapat(), harap));
    }

    test('tempelan utuh dengan pemisah lain, kursor tidak sah', () {
      final penyusun = const KalenderTanggalLahir().keyboardInputFormatters(const DefaultMaterialLocalizations()).single;
      final v = penyusun.formatEditUpdate(TextEditingValue.empty, const TextEditingValue(text: ' 15.08.2008 '));
      expect((v.text, v.selection.extentOffset), ('15/08/2008', 10));
    });
  });

  test('yang ditulis dialog dibaca kembali sebagai tanggal yang sama, dan kepalanya menyebut tahun', () {
    const kalender = KalenderTanggalLahir();
    const lokal = DefaultMaterialLocalizations();
    final t = DateTime(2005, 1, 20);
    expect(kalender.formatCompactDate(t, lokal), '20/01/2005');
    expect(kalender.parseCompactDate(kalender.formatCompactDate(t, lokal), lokal), t);
    expect(kalender.formatMediumDate(t, lokal), '20 Jan 2005');
  });
}
