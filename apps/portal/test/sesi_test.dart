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

  test('sudah selesai menurut daftar subtes tryout sekarang, bukan daftar saat subtes terakhir dikumpulkan (A-224)', () {
    Ujian tryout(List<String> subtes) => Ujian(
      id: 'to1',
      judul: 'Tryout Contoh',
      terbit: true,
      buka: DateTime.utc(2027),
      tutup: DateTime.utc(2028),
      subtes: [for (final id in subtes) Subtes(id: id, nama: id, durasiDetik: 1200)],
    );
    Sesi sesi(List<String> selesai) => Sesi(id: 'to1_a', uid: 'a', ujianId: 'to1', selesai: selesai.length == 2, subtesSelesai: selesai);

    expect(tryout(['pu', 'pk']).selesaiOleh(null), isFalse);
    expect(tryout(['pu', 'pk']).selesaiOleh(sesi(['pu'])), isFalse);
    expect(tryout(['pu', 'pk']).selesaiOleh(sesi(['pk', 'pu'])), isTrue);
    expect(tryout(['pu', 'pk', 'baru']).selesaiOleh(sesi(['pk', 'pu'])), isFalse, reason: 'subtes ditambah sesudah ia selesai');
    expect(tryout(['pu']).selesaiOleh(sesi(['pu'])), isTrue, reason: 'subtes yang belum ia kerjakan dihapus');
    expect(tryout(const []).selesaiOleh(sesi(['pu'])), isFalse);
  });
}
