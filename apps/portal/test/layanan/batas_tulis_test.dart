import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:portal/layanan/batas_tulis.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';

void main() {
  testWidgets('tulisan yang menunggu koneksi berhenti ditunggu dan melarang menyimpan ulang', (tester) async {
    final server = Completer<void>();
    Object? galat;
    unawaited(batasiTulis(server.future).then<void>((_) {}, onError: (Object e) => galat = e));
    await tester.pump(batasTulis - const Duration(seconds: 1));
    expect(galat, isNull);
    await tester.pump(const Duration(seconds: 1));
    expect(galat, galatTulisTertunda);
    expect(GalatBimbel.dari(galat!).pesan, contains('Jangan simpan ulang'));
    // Jawaban yang datang belakangan tidak menimbulkan galat tak tertangani.
    server.complete();
    await tester.pump();
  });

  test('tulisan yang berhasil dan yang ditolak diteruskan apa adanya', () async {
    expect(await batasiTulis(Future.value(7)), 7);
    await expectLater(batasiTulis(Future<void>.error(StateError('ditolak'))), throwsStateError);
  });
}
