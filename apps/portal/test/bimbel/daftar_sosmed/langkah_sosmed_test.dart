import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/halaman/bimbel/admin/langkah_pendaftaran.dart';

import '../admin/bantu_langkah.dart';

// Kartu "Syarat media sosial" di langkah Pendaftaran (A-124).

Finder get _simpan => find.widgetWithText(FilledButton, 'Simpan');
Finder _wajib(String peran, String platform) => find.byKey(ValueKey('wajib-sosmed-$peran-$platform'));
Finder _tautan(String platform) => find.byKey(ValueKey('tautan-sosmed-$platform'));

Future<PerekamSimpan> _pasang(WidgetTester tester, ProgramBimbel p, {bool bacaSaja = false}) =>
    pasangLangkah(tester, (r) => LangkahPendaftaran(konteks: r.konteks(p, bacaSaja: bacaSaja)), tinggi: 1200);

bool _dicentang(WidgetTester tester, Finder f) => tester.widget<CheckboxListTile>(f).value ?? false;

ProgramBimbel _denganSosmed(Map<String, Object?> sosmed, {String jenis = 'bimbel'}) =>
    jenis == 'bimbel' ? programUbah(timpa: {'sosmed': sosmed}) : ProgramBimbel.dariMap('seminar-1', {...programSeminar().keMap(), 'jenis': 'seminar', 'sosmed': sosmed});

void main() {
  setUpAll(siapkanLokal);

  testWidgets('program lama tanpa sosmed: tidak ada yang dicentang, tautan bawaan, dan simpan tidak mengirim sosmed', (tester) async {
    final r = await _pasang(tester, programUbah());
    expect(find.text('Syarat media sosial'), findsOneWidget);
    expect(find.text('Program ini belum mewajibkan bukti media sosial. Centang peran yang wajib mengunggah bukti.'), findsOneWidget);
    for (final peran in Kontrak.daftarPeran) {
      for (final f in Kontrak.daftarPlatformSosmed) {
        expect(_dicentang(tester, _wajib(peran, f)), isFalse, reason: '$peran $f');
      }
    }
    expect(tester.widget<TextField>(_tautan('instagram')).controller!.text, Kontrak.akunSosmedBawaanInstagram);
    await isi(tester, find.widgetWithText(TextField, 'Kuota tentor (1 sampai 300)'), '20');
    await ketuk(tester, _simpan);
    expect(r.panggilan.single.perubahan.containsKey('sosmed'), isFalse);
  });

  testWidgets('bimbel: centang per peran dan tautan baru dikirim utuh', (tester) async {
    final r = await _pasang(
      tester,
      _denganSosmed({
        'akun': {'instagram': Kontrak.akunSosmedBawaanInstagram, 'youtube': Kontrak.akunSosmedBawaanYoutube},
        'wajib': {
          'peserta': ['instagram', 'youtube'],
          'tentor': ['instagram', 'youtube'],
          'fasilitator': ['instagram', 'youtube'],
        },
      }),
    );
    expect(find.text('Program ini belum mewajibkan bukti media sosial. Centang peran yang wajib mengunggah bukti.'), findsNothing);
    expect(_dicentang(tester, _wajib('tentor', 'youtube')), isTrue);
    await ketuk(tester, _wajib('tentor', 'youtube'));
    await ketuk(tester, _wajib('fasilitator', 'instagram'));
    await isi(tester, _tautan('youtube'), 'https://www.youtube.com/@kanal-baru');
    await ketuk(tester, _simpan);
    expect(r.panggilan.single.perubahan['sosmed'], {
      'akun': {'instagram': Kontrak.akunSosmedBawaanInstagram, 'youtube': 'https://www.youtube.com/@kanal-baru'},
      'wajib': {
        'peserta': ['instagram', 'youtube'],
        'tentor': ['instagram'],
        'fasilitator': ['youtube'],
      },
    });
  });

  testWidgets('tautan yang bukan akun platformnya ditolak sebelum dikirim', (tester) async {
    final r = await _pasang(tester, programUbah());
    await isi(tester, _tautan('instagram'), 'https://www.youtube.com/@salah');
    await ketuk(tester, _simpan);
    expect(r.panggilan, isEmpty);
    expect(find.textContaining('Tautan Instagram harus https://www.instagram.com/nama-akun.'), findsWidgets);
    await isi(tester, _tautan('instagram'), 'https://www.instagram.com/akun');
    await isi(tester, _tautan('youtube'), 'https://www.youtube.com/');
    await ketuk(tester, _simpan);
    expect(r.panggilan, isEmpty);
    expect(find.textContaining('Tautan YouTube harus https://www.youtube.com/@nama-kanal.'), findsWidgets);
  });

  testWidgets('seminar: hanya centang peserta; tentor dan fasilitator dikirim kosong', (tester) async {
    final r = await _pasang(
      tester,
      _denganSosmed({
        'akun': {'instagram': Kontrak.akunSosmedBawaanInstagram, 'youtube': Kontrak.akunSosmedBawaanYoutube},
        'wajib': {
          'peserta': ['instagram', 'youtube'],
          'tentor': <String>[],
          'fasilitator': <String>[],
        },
      }, jenis: 'seminar'),
    );
    expect(find.text('Seminar hanya bisa mewajibkan bukti untuk peserta.'), findsOneWidget);
    expect(_wajib('tentor', 'instagram'), findsNothing);
    expect(_wajib('fasilitator', 'youtube'), findsNothing);
    await ketuk(tester, _wajib('peserta', 'youtube'));
    await ketuk(tester, _simpan);
    expect((r.panggilan.single.perubahan['sosmed'] as Map)['wajib'], {
      'peserta': ['instagram'],
      'tentor': <String>[],
      'fasilitator': <String>[],
    });
  });

  testWidgets('hanya-baca: centang dan tautan nonaktif', (tester) async {
    await _pasang(tester, programUbah(), bacaSaja: true);
    expect(tester.widget<CheckboxListTile>(_wajib('peserta', 'instagram')).onChanged, isNull);
    expect(tester.widget<TextField>(_tautan('youtube')).enabled, isFalse);
  });
}
