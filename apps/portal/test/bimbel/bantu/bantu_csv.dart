/// Urai isi CSV berpemisah titik koma (sel boleh dikutip dan banyak baris).
List<List<String>> uraiCsv(String isi) {
  final baris = <List<String>>[];
  var sel = StringBuffer();
  var kolom = <String>[];
  var dikutip = false;
  void tutupSel() {
    kolom.add(sel.toString());
    sel = StringBuffer();
  }

  for (var i = 0; i < isi.length; i++) {
    final c = isi[i];
    if (dikutip) {
      if (c != '"') {
        sel.write(c);
      } else if (i + 1 < isi.length && isi[i + 1] == '"') {
        sel.write('"');
        i++;
      } else {
        dikutip = false;
      }
    } else if (c == '"') {
      dikutip = true;
    } else if (c == ';') {
      tutupSel();
    } else if (c == '\n') {
      tutupSel();
      baris.add(kolom);
      kolom = <String>[];
    } else {
      sel.write(c);
    }
  }
  tutupSel();
  baris.add(kolom);
  return baris;
}

/// Baris data sebagai peta judul kolom ke isi.
List<Map<String, String>> petaCsv(String isi) {
  final baris = uraiCsv(isi);
  return [
    for (final b in baris.skip(1)) {for (var i = 0; i < baris.first.length; i++) baris.first[i]: b[i]},
  ];
}
