import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portal/util/bimbel/suntingan_belum_disimpan.dart';
import 'package:portal/util/tahan_tutup.dart';

void main() {
  late List<bool> pertanyaan;
  final asli = aturPertanyaanPeramban;

  setUp(() {
    pertanyaan = [];
    aturPertanyaanPeramban = pertanyaan.add;
  });
  tearDown(() {
    lepasSemuaTahan();
    aturPertanyaanPeramban = asli;
  });

  test('dua penahan: dipasang sekali, dan baru dilepas sesudah yang terakhir selesai', () {
    final a = Object();
    final b = Object();
    tahanTutup(a, true);
    tahanTutup(b, true);
    tahanTutup(a, true);
    expect(pertanyaan, [true]);
    tahanTutup(a, false);
    expect(pertanyaan, [true]);
    tahanTutup(b, false);
    tahanTutup(b, false);
    expect(pertanyaan, [true, false]);
  });

  test('lepasSemuaTahan: pertanyaan dilepas walau masih ada penahan, dan bisa dipasang lagi', () {
    final a = Object();
    lepasSemuaTahan();
    expect(pertanyaan, isEmpty);
    tahanTutup(a, true);
    tahanTutup(Object(), true);
    lepasSemuaTahan();
    expect(pertanyaan, [true, false]);
    tahanTutup(a, true);
    expect(pertanyaan, [true, false, true]);
  });

  group('penanda suntingan', () {
    test('editor dengan perubahan menahan tab sampai semuanya disimpan atau dibuang', () {
      final wadah = ProviderContainer();
      addTearDown(wadah.dispose);
      final penanda = wadah.read(suntinganBelumDisimpanProvider);
      final editor = Object();
      final lain = Object();
      penanda.atur(editor, false);
      expect(pertanyaan, isEmpty);
      penanda.atur(editor, true, lingkup: '/profil');
      penanda.atur(editor, true, lingkup: '/profil');
      penanda.atur(lain, true);
      expect(pertanyaan, [true]);
      penanda.lepas(editor);
      expect(pertanyaan, [true]);
      penanda.atur(lain, false);
      expect(pertanyaan, [true, false]);
    });

    test('portal dibuang selagi ada perubahan: tahanan ikut dilepas', () {
      final wadah = ProviderContainer();
      wadah.read(suntinganBelumDisimpanProvider).atur(Object(), true);
      expect(pertanyaan, [true]);
      wadah.dispose();
      expect(pertanyaan, [true, false]);
    });

    test('subtes yang sedang dikerjakan tidak menahan tab: jawabannya tersimpan sendiri', () {
      final wadah = ProviderContainer();
      addTearDown(wadah.dispose);
      wadah.read(pengerjaanBerjalanProvider).atur(Object(), true);
      expect(pertanyaan, isEmpty);
    });
  });
}
