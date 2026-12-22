import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/model.dart';
import 'package:portal/tema.dart';
import 'package:portal/widget/jawaban.dart';
import 'package:portal/widget/konten.dart';

const _bs = SoalPeserta(
  id: 'b1',
  tipe: TipeSoal.bs,
  teks: 'Tentukan',
  pernyataan: [Opsi('p1', 'Pernyataan satu'), Opsi('p2', 'Pernyataan dua')],
);

Future<void> _pasang(WidgetTester tester, Widget anak) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(theme: buatTema(), home: Scaffold(body: SingleChildScrollView(child: anak))));
}

void main() {
  testWidgets('Benar/Salah: daerah sentuh tiap bulatan paling kecil 48 x 48', (tester) async {
    Object? jawaban;
    await _pasang(tester, InputJawaban(soal: _bs, jawaban: const <String, Object?>{}, onUbah: (j) => jawaban = j));
    final bulatan = find.byType(InkResponse);
    final jumlah = tester.widgetList(bulatan).length;
    expect(jumlah, greaterThanOrEqualTo(4));
    for (var i = 0; i < jumlah; i++) {
      final u = tester.getSize(bulatan.at(i));
      expect(u.shortestSide, greaterThanOrEqualTo(48));
    }
    // Menekan di tepi, di luar lingkaran 28 px yang terlihat.
    await tester.tapAt(tester.getCenter(bulatan.first) + const Offset(20, 0));
    expect(jawaban, isNotNull);
  });

  testWidgets('pembahasan Benar/Salah: jawaban keliru bertanda silang, kuncinya bertanda centang', (tester) async {
    final semantik = tester.ensureSemantics();
    await _pasang(tester, const InputJawaban(soal: _bs, jawaban: {'p1': true, 'p2': true}, kunci: {'p1': true, 'p2': false}));
    expect(find.byIcon(Icons.close), findsOneWidget);
    expect(find.byIcon(Icons.check), findsNWidgets(2), reason: 'p1 dijawab benar; p2 kuncinya "Salah"');
    expect(find.bySemanticsLabel(RegExp('jawabanmu salah')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('jawaban benar')), findsNWidgets(2));
    semantik.dispose();
  });

  test('rumus satu simbol selalu digambar dengan dua goresan', () {
    expect(Konten.rumusSelaluTampil('x'), startsWith('x'));
    expect(Konten.rumusSelaluTampil('x'), contains(r'\rule'));
    expect(Konten.rumusSelaluTampil(' '), ' ');
  });
}
