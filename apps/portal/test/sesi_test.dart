import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';

void main() {
  test('sesi tryout muncul setelah dibuat server, walau awalnya belum ada', () async {
    final aliran = StreamController<List<Sesi>>();
    addTearDown(aliran.close);
    final kontainer = ProviderContainer(overrides: [sesiSayaProvider.overrideWith((ref) => aliran.stream)]);
    addTearDown(kontainer.dispose);
    final dengar = kontainer.listen(sesiProvider('to1'), (_, _) {});

    aliran.add(const []);
    await Future<void>.delayed(Duration.zero);
    expect(dengar.read().hasError, isFalse);
    expect(dengar.read().value, isNull);

    aliran.add(const [
      Sesi(id: 'to2_a', uid: 'a', ujianId: 'to2'),
      Sesi(id: 'to1_a', uid: 'a', ujianId: 'to1', subtesSelesai: ['pu']),
    ]);
    await Future<void>.delayed(Duration.zero);
    expect(dengar.read().value?.id, 'to1_a');
    expect(dengar.read().value?.subtesSelesai, ['pu']);
  });
}
