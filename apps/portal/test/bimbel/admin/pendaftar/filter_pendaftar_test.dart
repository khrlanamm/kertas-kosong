import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/halaman/bimbel/admin/langkah_pendaftar.dart';
import 'package:portal/tema.dart';

import '../../bantu/bantu_telusur.dart';
import '../../bantu/fixture_bimbel.dart';
import 'bantu_seleksi.dart';

// Tiga filter langkah Pendaftar diukur dengan huruf portal (A-212). Di layar 768 px tiga kolom menyisakan 180 px untuk teks,
// sedangkan "Menunggu dan diterima" selebar 189 px, jadi yang terbaca hanya "Menunggu dan".

const _status = 'Menunggu dan diterima';

Future<void> _pasang(WidgetTester tester, {required double lebar, double tinggi = 1200, double skala = 1.0}) => pasang(
  tester,
  const LangkahPendaftar(programId: pid),
  lebar: lebar,
  tinggi: tinggi,
  skala: skala,
  tema: buatTema(),
  siapkan: (r) {
    r.isiProgram(pid, programBimbel());
    r.isiPendaftarProgram(pid, [buatPeserta('p1')]);
  },
);

/// Paragraf nilai yang tampil di dropdown [kunci]. Semua pilihan dibangun bertumpuk; yang tampil adalah [teks].
RenderParagraph _nilai(WidgetTester tester, String kunci, String teks) => paragraf(tester, find.descendant(of: find.byKey(ValueKey(kunci)), matching: find.text(teks)));

int _baris(RenderParagraph p, String teks) => p.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: teks.length)).map((k) => k.top.round()).toSet().length;

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await muatFontPortal();
  });

  for (final (lebar, kolom) in const [(768.0, 2), (900.0, 3), (1366.0, 3)]) {
    testWidgets('filter Status terbaca utuh di ${lebar.toInt()} px, $kolom kolom', (tester) async {
      await _pasang(tester, lebar: lebar);
      final p = _nilai(tester, 'saring-status', _status);
      expect(_baris(p, _status), 1);
      expect(p.didExceedMaxLines, isFalse);
      final atas = [for (final k in ['saring-status', 'saring-kelas', 'saring-urutan']) tester.getTopLeft(find.byKey(ValueKey(k))).dy];
      expect(atas.where((y) => y == atas.first), hasLength(kolom));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('huruf besar di layar 360 px: satu baris berakhir elipsis, bukan kata yang hilang', (tester) async {
    await _pasang(tester, lebar: 360, tinggi: 640, skala: 2.0);
    await gulirKe(tester, find.byKey(const ValueKey('saring-status')));
    final p = _nilai(tester, 'saring-status', _status);
    expect(p.maxLines, 1);
    expect(p.overflow, TextOverflow.ellipsis);
    expect(p.didExceedMaxLines, isTrue, reason: 'tidak muat, jadi elipsisnya memang tampil');
    expect(tester.takeException(), isNull);
  });
}
