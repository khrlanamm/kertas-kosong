import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart' show PendaftarProgram;
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/halaman/bimbel/admin/jadwal/pindah_langkah.dart';
import 'package:portal/halaman/bimbel/admin/langkah_pendaftaran.dart';
import 'package:portal/halaman/bimbel/admin/widget_program.dart' show PermintaanBagian;
import 'package:portal/tema.dart' show Warna;

import 'bantu_langkah.dart';
import 'pendaftar/bantu_seleksi.dart' show buatPeserta, buatStaf;
import '../bantu/bantu_telusur.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart' show kasusSah;

Finder _kolom(String label) => find.widgetWithText(TextField, label);
Finder get _simpan => find.widgetWithText(FilledButton, 'Simpan');
Finder _tab(String peran) => find.byKey(ValueKey('tab-pendaftaran-$peran'));
const _asal = 'https://portal.contoh.id';

Future<PerekamSimpan> _pasang(
  WidgetTester tester,
  ProgramBimbel p, {
  double lebar = 390,
  double tinggi = 844,
  double skala = 1,
  bool bacaSaja = false,
  PermintaanBagian? bagian,
  Map<String, int> peringatanBagian = const {},
  FakeRepoBimbel? repo,
  ValueChanged<String>? padaPindah,
}) => pasangLangkah(
  tester,
  (r) => NotificationListener<PindahLangkahNotification>(
    onNotification: (n) {
      padaPindah?.call(n.langkah);
      return true;
    },
    child: LangkahPendaftaran(konteks: r.konteks(p, bacaSaja: bacaSaja, bagian: bagian, peringatanBagian: peringatanBagian), asalTautan: _asal),
  ),
  repo: repo,
  lebar: lebar,
  tinggi: tinggi,
  skala: skala,
);

/// Buka tab peran [peran] (bimbel).
Future<void> _bukaTab(WidgetTester tester, String peran) async {
  await gulirKeAwal(tester);
  await ketuk(tester, _tab(peran));
}

/// Program terbit yang kuota tentor dan fasilitatornya kosong; [tanggal] false: tanggal buka dan tutupnya juga kosong.
ProgramBimbel _stafTanpaKuota({required bool tanggal}) {
  final asal = kasusSah('program').first.data['pendaftaran'] as Map;
  return programUbah(timpa: {
    'pendaftaran': {
      'peserta': asal['peserta'],
      for (final peran in ['tentor', 'fasilitator'])
        peran: {...asal[peran] as Map, 'kuota': null, if (!tanggal) ...{'buka': null, 'tutup': null}},
    },
  });
}

void main() {
  setUpAll(siapkanLokal);

  testWidgets('bimbel: tab Peserta, Tentor, Fasilitator; hanya kartu terpilih yang dibangun, isian bertahan saat berganti tab', (tester) async {
    await _pasang(tester, programUbah());
    for (final peran in ['peserta', 'tentor', 'fasilitator']) {
      expect(_tab(peran), findsOneWidget, reason: peran);
    }
    expect(find.text('Pendaftaran Peserta'), findsOneWidget);
    expect(find.text('Pendaftaran Tentor'), findsNothing);
    expect(find.text('Pendaftaran Fasilitator'), findsNothing);
    expect(tester.widget<TextField>(_kolom('Kuota peserta (1 sampai 300)')).controller!.text, '200');
    expect(find.text('Seleksi manual'), findsOneWidget);
    expect(tester.widget<TextField>(_kolom('Pertanyaan peserta 1')).controller!.text, 'Dari mana kamu tahu program ini?');

    await _bukaTab(tester, 'tentor');
    expect(find.text('Pendaftaran Tentor'), findsOneWidget);
    expect(find.text('Pendaftaran Peserta'), findsNothing);
    expect(tester.widget<TextField>(_kolom('Kuota tentor (1 sampai 300)')).controller!.text, '14');
    expect(find.text('Seleksi tentor dan fasilitator selalu manual oleh panitia.'), findsOneWidget);
    await isi(tester, _kolom('Kuota tentor (1 sampai 300)'), '20');

    await _bukaTab(tester, 'fasilitator');
    expect(find.text('Pendaftaran Fasilitator'), findsOneWidget);
    await _bukaTab(tester, 'tentor');
    expect(tester.widget<TextField>(_kolom('Kuota tentor (1 sampai 300)')).controller!.text, '20');
    expect(find.text('Belum disimpan'), findsOneWidget);
  });

  testWidgets('tab dari permintaan bagian (tautan panel kesiapan); lencana kesiapan per peran', (tester) async {
    await _pasang(tester, programUbah(), bagian: const PermintaanBagian('fasilitator', 1), peringatanBagian: {'tentor': 2});
    expect(find.text('Pendaftaran Fasilitator'), findsOneWidget);
    expect(find.byKey(const ValueKey('lencana-kesiapan-tentor')), findsOneWidget);
    expect(find.byKey(const ValueKey('lencana-kesiapan-peserta')), findsNothing);
    expect(find.byKey(const ValueKey('lencana-kesiapan-fasilitator')), findsNothing);
  });

  testWidgets('simpan dengan galat: tab peran pertama yang bergalat dibuka dan daftar galatnya terlihat', (tester) async {
    final r = await _pasang(tester, programUbah());
    await _bukaTab(tester, 'fasilitator');
    await isi(tester, _kolom('Kuota fasilitator (1 sampai 300)'), '999');
    await _bukaTab(tester, 'peserta');
    expect(find.byKey(const ValueKey('lencana-galat-fasilitator')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('lencana-galat-fasilitator')), matching: find.text('1')), findsOneWidget);
    expect(find.byKey(const ValueKey('lencana-galat-peserta')), findsNothing);
    expect(find.text('• Kuota harus 1 sampai 300.'), findsNothing, reason: 'kartu fasilitator tidak dibangun');

    await ketuk(tester, _simpan);
    expect(r.panggilan, isEmpty);
    expect(find.text('Pendaftaran Fasilitator'), findsOneWidget);
    final galat = find.text('• Kuota harus 1 sampai 300.');
    expect(galat, findsOneWidget);
    final y = tester.getCenter(galat).dy;
    expect(y, inInclusiveRange(0, 844), reason: 'daftar galat digulir ke layar');
  });

  testWidgets('di bawah editor panduan tertulis tempat panduannya tampil, menurut perannya (A-199)', (tester) async {
    await _pasang(tester, programUbah());
    const letak = {
      'peserta': 'Tampil di halaman program dan di beranda peserta: di atas sampai pertemuan pertamanya selesai, sesudah itu di bawah.',
      'tentor': 'Tampil di halaman program dan di bagian bawah beranda tentor.',
      'fasilitator': 'Tampil di halaman program dan di bagian atas beranda fasilitator.',
    };
    for (final peran in letak.keys) {
      await _bukaTab(tester, peran);
      for (final e in letak.entries) {
        expect(find.text(e.value), e.key == peran ? findsOneWidget : findsNothing, reason: '${e.key} di tab $peran');
      }
      final kolom = find.widgetWithText(TextField, 'Panduan $peran');
      expect(tester.getTopLeft(find.text(letak[peran]!)).dy, greaterThan(tester.getBottomLeft(kolom).dy));
    }
  });

  testWidgets('seminar: hanya kartu peserta, tanpa panduan, kuota boleh lebih dari 300', (tester) async {
    final r = await _pasang(tester, programSeminar());
    expect(find.text('Pendaftaran Peserta'), findsOneWidget);
    expect(find.text('Pendaftaran Tentor'), findsNothing);
    expect(find.textContaining('Panduan peserta'), findsNothing);
    expect(find.textContaining('Tampil di halaman program'), findsNothing);
    expect(tester.widget<TextField>(_kolom('Kuota peserta')).controller!.text, '1000');
    await isi(tester, _kolom('Kuota peserta'), '1200');
    await ketuk(tester, find.byKey(const ValueKey('jenjang-peserta-sma')));
    await ketuk(tester, _simpan);
    final p = r.panggilan.single.perubahan;
    expect(p.keys.toSet(), {'buka', 'tutup', 'kuota', 'seleksi', 'pendaftaran'});
    expect(((p['pendaftaran'] as Map)['peserta'] as Map)['jenjang'], ['sma']);
    expect(p['kuota'], 1200);
    expect(p['seleksi'], 'otomatis');
    final pendaftaran = p['pendaftaran'] as Map;
    expect(pendaftaran['tentor'], programSeminar().aturan(PeranProgram.tentor).keMapStaf());
  });

  testWidgets('kuota seminar dengan koma atau minus ditolak, karena yang tersimpan sebagai 0 berarti tanpa batas; kosong dan 0 tetap boleh (A-216)', (tester) async {
    Future<PerekamSimpan> buka() async {
      final r = await _pasang(tester, programSeminar());
      await ketuk(tester, find.byKey(const ValueKey('jenjang-peserta-sma')));
      return r;
    }

    final r = await buka();
    for (final teks in ['2,5', '-5']) {
      await isi(tester, _kolom('Kuota peserta'), teks);
      expect(tester.widget<TextField>(_kolom('Kuota peserta')).controller!.text, teks);
      expect(find.text('Isi bilangan bulat, tanpa koma, titik, atau minus.'), findsOneWidget, reason: teks);
      expect(find.text('• Kuota harus bilangan bulat 0 atau lebih.'), findsOneWidget, reason: teks);
      await ketuk(tester, _simpan);
      expect(r.panggilan, isEmpty, reason: teks);
      await tutupPesan(tester);
    }
    for (final teks in ['', '0']) {
      final r = await buka();
      await isi(tester, _kolom('Kuota peserta'), teks);
      await ketuk(tester, _simpan);
      expect(r.panggilan.single.perubahan['kuota'], 0, reason: 'kuota "$teks"');
    }
  });

  testWidgets('tautan pendaftaran per peran tampil lengkap dan bisa disalin', (tester) async {
    final disalin = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') disalin.add((call.arguments as Map)['text'] as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await _pasang(tester, programUbah());
    expect(find.text('$_asal/program/prog-uji-2027/daftar/peserta'), findsOneWidget);
    await _bukaTab(tester, 'fasilitator');
    expect(find.text('$_asal/program/prog-uji-2027/daftar/fasilitator'), findsOneWidget);
    await _bukaTab(tester, 'tentor');
    expect(find.text('$_asal/program/prog-uji-2027/daftar/tentor'), findsOneWidget);
    await ketuk(tester, find.text('Salin tautan tentor'));
    expect(disalin, ['$_asal/program/prog-uji-2027/daftar/tentor']);
    expect(find.text('Tautan disalin.'), findsOneWidget);
  });

  testWidgets('tanpa asal http(s) (mis. di tes) tautan berupa jalur saja; seminar memakai halaman program', (tester) async {
    await pasangLangkah(tester, (r) => LangkahPendaftaran(konteks: r.konteks(programDraf())));
    expect(find.text('/program/prog-uji-2027/daftar/peserta'), findsOneWidget);
    expect(find.text('Tautan ini baru bisa dipakai setelah program diterbitkan.'), findsOneWidget);
    await _bukaTab(tester, 'tentor');
    expect(find.text('Tautan ini baru bisa dipakai setelah program diterbitkan.'), findsOneWidget);
    await pasangLangkah(tester, (r) => LangkahPendaftaran(konteks: r.konteks(programSeminar())));
    expect(find.text('/program/seminar-1'), findsOneWidget);
    expect(jalurTautanDaftar(programSeminar(), PeranProgram.peserta), '/program/seminar-1');
  });

  test('program dengan alamat tetap: tautan memakai slug, bukan id dokumen', () {
    expect(jalurTautanDaftar(programUbah(id: 'x5cogOckntpq5ue0jZ7R'), PeranProgram.tentor), '/program/bimbel-ayo-kuliah-2027/daftar/tentor');
    expect(jalurTautanDaftar(programUbah(nama: 'seminar lama dengan kuota besar', id: 'Zb028h0RMUeRy92mMq61'), PeranProgram.peserta), '/program/seminar-ayo-kuliah-2027');
  });

  testWidgets('simpan mengirim kunci pendaftaran dan panduan saja, dengan seleksi otomatis', (tester) async {
    final program = programUbah();
    final r = await _pasang(tester, program);
    await ketuk(tester, find.text('Otomatis'));
    await _bukaTab(tester, 'tentor');
    await isi(tester, _kolom('Kuota tentor (1 sampai 300)'), '20');
    await ketuk(tester, _simpan);
    final p = r.panggilan.single.perubahan;
    expect(p.keys.toSet(), {'buka', 'tutup', 'kuota', 'seleksi', 'pendaftaran', 'panduan'});
    expect(p['seleksi'], 'otomatis');
    expect(p['kuota'], 200);
    expect(p['buka'], program.aturan(PeranProgram.peserta).buka!.millisecondsSinceEpoch);
    final pendaftaran = p['pendaftaran'] as Map;
    expect((pendaftaran['peserta'] as Map).keys.toSet(), {'info', 'pertanyaan', 'jenjang'});
    expect((pendaftaran['tentor'] as Map)['kuota'], 20);
    expect((pendaftaran['tentor'] as Map).keys.toSet(), {'buka', 'tutup', 'kuota', 'info', 'pertanyaan', 'jenjang'});
    // Jenjang yang sudah diatur tidak hilang saat disimpan.
    expect((pendaftaran['peserta'] as Map)['jenjang'], program.aturan(PeranProgram.peserta).jenjang);
    expect((pendaftaran['fasilitator'] as Map)['kuota'], 14);
    expect(p['panduan'], {'peserta': 'Panduan peserta.', 'tentor': 'Panduan tentor.', 'fasilitator': 'Panduan fasilitator.'});
    expect(find.text('Tersimpan'), findsOneWidget);
  });

  group('Otomatis tidak menerima yang sudah menunggu (A-211)', () {
    final spanduk = find.textContaining('masih menunggu');
    final program = programUbah();
    FakeRepoBimbel repo(List<PendaftarProgram> daftar) => FakeRepoBimbel()..isiPendaftarProgram(program.id, daftar);

    testWidgets('jumlah peserta yang menunggu tampil selama Otomatis dipilih, dengan jalan ke langkah Pendaftar', (tester) async {
      final pindah = <String>[];
      await _pasang(
        tester,
        program,
        repo: repo([buatPeserta('p1'), buatPeserta('p2'), buatPeserta('p3', status: 'diterima', kelas: 'A'), buatStaf('t1')]),
        padaPindah: pindah.add,
      );
      expect(spanduk, findsNothing, reason: 'Seleksi manual');
      await ketuk(tester, find.text('Otomatis'));
      expect(
        find.text('2 peserta masih menunggu. Seleksi otomatis hanya berlaku untuk pendaftar baru, jadi terima atau tolak mereka di langkah Pendaftar.'),
        findsOneWidget,
      );
      await ketuk(tester, find.widgetWithText(TextButton, 'Buka Pendaftar'));
      expect(pindah, ['pendaftar']);
      await ketuk(tester, find.text('Seleksi manual'));
      expect(spanduk, findsNothing);
    });

    testWidgets('tidak tampil bila hanya tentor yang menunggu, dan selama daftar pendaftar belum termuat', (tester) async {
      await _pasang(tester, program, repo: repo([buatStaf('t1'), buatPeserta('p1', status: 'diterima', kelas: 'A')]));
      await ketuk(tester, find.text('Otomatis'));
      expect(spanduk, findsNothing);
      await _pasang(tester, program);
      await ketuk(tester, find.text('Otomatis'));
      expect(spanduk, findsNothing);
    });

    testWidgets('tidak tampil di program yang hanya bisa dibaca: pendaftarnya tidak bisa diputuskan lagi', (tester) async {
      final otomatis = programUbah(timpa: {'status': 'selesai', 'seleksi': Kontrak.seleksiOtomatis});
      await _pasang(tester, otomatis, repo: repo([buatPeserta('p1')]), bacaSaja: true);
      expect(tester.widget<RadioGroup<bool>>(find.byType(RadioGroup<bool>)).groupValue, isFalse);
      expect(spanduk, findsNothing);
    });
  });

  testWidgets('kuota di luar 1..300 ditolak; kosong ditolak bila program sudah terbit, boleh saat draf', (tester) async {
    final r = await _pasang(tester, programUbah());
    await isi(tester, _kolom('Kuota peserta (1 sampai 300)'), '301');
    expect(find.text('• Kuota harus 1 sampai 300.'), findsOneWidget);
    await isi(tester, _kolom('Kuota peserta (1 sampai 300)'), '0');
    expect(find.text('• Kuota harus 1 sampai 300.'), findsOneWidget);
    await isi(tester, _kolom('Kuota peserta (1 sampai 300)'), '');
    expect(find.text('• Kuota wajib diisi, 1 sampai 300.'), findsOneWidget);
    await ketuk(tester, _simpan);
    expect(r.panggilan, isEmpty);

    final r2 = await _pasang(tester, programDraf(timpa: {'kuota': 0}));
    await isi(tester, _kolom('Pertanyaan peserta 1'), 'Pertanyaan baru?');
    expect(find.textContaining('Kuota wajib diisi'), findsNothing);
    await ketuk(tester, _simpan);
    expect(r2.panggilan.single.perubahan['kuota'], 0);
  });

  testWidgets('program terbit: kuota staf hanya wajib bila tanggal buka dan tutupnya terisi (A-209)', (tester) async {
    final r = await _pasang(tester, _stafTanpaKuota(tanggal: false));
    await isi(tester, _kolom('Kuota peserta (1 sampai 300)'), '150');
    await ketuk(tester, _simpan);
    final p = r.panggilan.single.perubahan;
    expect(p['kuota'], 150);
    for (final peran in ['tentor', 'fasilitator']) {
      expect(((p['pendaftaran'] as Map)[peran] as Map)['kuota'], isNull, reason: peran);
    }

    final r2 = await _pasang(tester, _stafTanpaKuota(tanggal: true));
    await isi(tester, _kolom('Kuota peserta (1 sampai 300)'), '150');
    await ketuk(tester, _simpan);
    expect(r2.panggilan, isEmpty);
    expect(find.text('Pendaftaran Tentor'), findsOneWidget, reason: 'tab yang bergalat dibuka');
    expect(find.text('• Kuota wajib diisi, 1 sampai 300.'), findsOneWidget);
  });

  testWidgets('kolom kuota menyebut berapa yang sudah terpakai per peran; tidak ada selama nol (A-209)', (tester) async {
    String? bantuan(String label) => tester.widget<TextField>(_kolom(label)).decoration!.helperText;
    await _pasang(tester, programUbah(timpa: {'jumlahPendaftar': 5, 'jumlahTentor': 3, 'jumlahFasilitator': 0}));
    expect(bantuan('Kuota peserta (1 sampai 300)'), 'Sudah terpakai 5.');
    await _bukaTab(tester, 'tentor');
    expect(bantuan('Kuota tentor (1 sampai 300)'), 'Sudah terpakai 3.');
    await _bukaTab(tester, 'fasilitator');
    expect(bantuan('Kuota fasilitator (1 sampai 300)'), isNull);

    ProgramBimbel seminar(int terpakai) => programUbah(nama: 'seminar lama dengan kuota besar', timpa: {'jumlahPendaftar': terpakai});
    await _pasang(tester, seminar(5));
    expect(bantuan('Kuota peserta'), 'Kosong atau 0 = tanpa batas. Sudah terpakai 5.');
    await _pasang(tester, seminar(0));
    expect(bantuan('Kuota peserta'), 'Kosong atau 0 = tanpa batas');

    await _pasang(tester, seminar(5), skala: 2);
    await tester.ensureVisible(find.text('Kosong atau 0 = tanpa batas. Sudah terpakai 5.'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('kuota dan tanggal yang salah ditandai di kolomnya, bukan hanya di daftar galat di dasar kartu', (tester) async {
    final kuota = _kolom('Kuota peserta (1 sampai 300)');
    String? galatKuota() => tester.widget<TextField>(kuota).decoration!.errorText;
    final waktu = find.text('Isi tanggal buka dan tanggal tutup sekaligus.');
    await _pasang(tester, programUbah());
    expect(galatKuota(), isNull);
    await isi(tester, kuota, '0');
    expect(galatKuota(), 'Kuota harus 1 sampai 300.');
    await ketuk(tester, find.byTooltip('Kosongkan Tutup').first);
    expect(waktu, findsOneWidget);
    expect(tester.widget<Text>(waktu).style!.color, Warna.salah);
    expect(tester.getTopLeft(waktu).dy, lessThan(tester.getTopLeft(kuota).dy), reason: 'di bawah tombol Buka dan Tutup');
    await isi(tester, kuota, '150');
    expect(galatKuota(), isNull);
    await ketuk(tester, find.byTooltip('Kosongkan Buka').first);
    expect(waktu, findsNothing);
  });

  testWidgets('tutup harus setelah buka, dan buka-tutup harus terisi sekaligus', (tester) async {
    final terbalik = programUbah(timpa: {'buka': ts(DateTime.utc(2027, 2, 1)), 'tutup': ts(DateTime.utc(2027, 1, 1))});
    final r = await _pasang(tester, terbalik);
    await isi(tester, _kolom('Kuota peserta (1 sampai 300)'), '150');
    expect(find.text('• Tutup harus setelah buka.'), findsOneWidget);
    await ketuk(tester, _simpan);
    expect(r.panggilan, isEmpty);

    final r2 = await _pasang(tester, programUbah());
    await ketuk(tester, find.byTooltip('Kosongkan Tutup').first);
    expect(find.text('• Isi tanggal buka dan tanggal tutup sekaligus.'), findsOneWidget);
    await ketuk(tester, find.byTooltip('Kosongkan Buka').first);
    expect(find.text('• Isi tanggal buka dan tanggal tutup sekaligus.'), findsNothing);
    await ketuk(tester, _simpan);
    expect(r2.panggilan.single.perubahan['buka'], isNull);
    expect(r2.panggilan.single.perubahan['tutup'], isNull);
  });

  testWidgets('pertanyaan tambahan: tambah, validasi label dan panjang, hapus, dan batas lima belas', (tester) async {
    final r = await _pasang(tester, programUbah());
    await ketuk(tester, find.widgetWithText(OutlinedButton, 'Tambah pertanyaan').first);
    expect(find.text('Pertanyaan tambahan (2 dari 15)'), findsOneWidget);
    expect(find.textContaining('Pertanyaan 2: tulis pertanyaannya'), findsOneWidget);
    await ketuk(tester, _simpan);
    expect(r.panggilan, isEmpty);
    // Pesan galat di bawah layar menutupi tombol Simpan: di sini langkahnya dipasang tanpa kerangka editor.
    await tutupPesan(tester);
    await isi(tester, _kolom('Pertanyaan peserta 2'), 'Kelas berapa kamu?');
    await isi(tester, _kolom('Batas karakter (pertanyaan 2)'), '5000');
    expect(find.textContaining('Pertanyaan 2: panjang jawaban 1 sampai ${Kontrak.batasPendaftaranTeksMaks} karakter.'), findsOneWidget);
    await isi(tester, _kolom('Batas karakter (pertanyaan 2)'), '120');
    await ketuk(tester, find.text('Wajib dijawab (pertanyaan peserta 2)'));
    await ketuk(tester, _simpan);
    final tanya = (((r.panggilan.single.perubahan['pendaftaran'] as Map)['peserta']) as Map)['pertanyaan'] as List;
    expect(tanya, hasLength(2));
    expect((tanya[1] as Map)['label'], 'Kelas berapa kamu?');
    expect((tanya[1] as Map)['maks'], 120);
    expect((tanya[1] as Map)['wajib'], isTrue);
    expect((tanya[1] as Map)['id'], matches(RegExp(r'^[a-z0-9]{1,12}$')));

    final penuh = programUbah(nama: 'lima belas pertanyaan, lima di antaranya unggahan');
    await _pasang(tester, penuh);
    expect(find.text('Pertanyaan tambahan (15 dari 15)'), findsOneWidget);
    expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Tambah pertanyaan').first).onPressed, isNull);
    await ketuk(tester, find.byTooltip('Hapus pertanyaan 15 untuk peserta'));
    expect(find.text('Pertanyaan tambahan (14 dari 15)'), findsOneWidget);
  });

  testWidgets('data otomatis: tertutup di awal, di atas pertanyaan, dan data status mengikuti centang', (tester) async {
    await _pasang(tester, programUbah());
    Finder diKartu(String peran, String teks) => find.descendant(of: find.byKey(ValueKey('data-otomatis-$peran')), matching: find.text(teks));
    for (final peran in ['tentor', 'fasilitator', 'peserta']) {
      await _bukaTab(tester, peran);
      expect(diKartu(peran, 'Data otomatis'), findsOneWidget, reason: peran);
      expect(diKartu(peran, 'Nomor WhatsApp'), findsNothing, reason: '$peran: tertutup di awal');
    }
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('data-otomatis-peserta'))).dy,
      lessThan(tester.getTopLeft(find.text('Pertanyaan tambahan (1 dari 15)')).dy),
    );

    await ketuk(tester, diKartu('peserta', 'Data otomatis'));
    for (final teks in [
      'Semua di bawah ini sudah terkumpul otomatis, jadi tidak perlu ditanyakan lagi di pertanyaan tambahan.',
      'Data profil',
      'Foto profil',
      'Email akun',
      'Nomor WhatsApp',
      'Kode pos',
      'Data status',
      'Siswa SMA',
      'Kelas',
      'Gap Year',
      'Tahun lulus',
      'Persetujuan data, rekaman kelas, dan kontrak belajar',
      'Izin orang tua atau wali (pendaftar di bawah 18 tahun)',
    ]) {
      expect(diKartu('peserta', teks), findsOneWidget, reason: teks);
    }
    expect(diKartu('peserta', 'S1: universitas, fakultas, program studi, tahun masuk'), findsNothing);
    expect(diKartu('peserta', 'Pengalaman mengajar (tidak wajib)'), findsNothing);

    // Mencentang status langsung mengubah isinya tanpa menutup kotak.
    await ketuk(tester, find.byKey(const ValueKey('jenjang-peserta-sma')));
    expect(diKartu('peserta', 'Kelas'), findsNothing);
    expect(diKartu('peserta', 'Tahun lulus'), findsOneWidget);
    await ketuk(tester, find.byKey(const ValueKey('jenjang-peserta-gapYear')));
    expect(diKartu('peserta', 'Centang status yang boleh mendaftar untuk melihat data status yang ikut.'), findsOneWidget);
    expect(diKartu('peserta', 'Tahun lulus'), findsNothing);
    await ketuk(tester, find.byKey(const ValueKey('jenjang-peserta-s2')));
    expect(diKartu('peserta', 'S1: universitas, fakultas, program studi, tahun masuk'), findsOneWidget);
    expect(diKartu('peserta', 'S2: universitas, fakultas, program studi, tahun masuk'), findsOneWidget);
    expect(diKartu('peserta', 'Centang status yang boleh mendaftar untuk melihat data status yang ikut.'), findsNothing);

    await _bukaTab(tester, 'tentor');
    await ketuk(tester, diKartu('tentor', 'Data otomatis'));
    for (final teks in [
      'Mapel yang ingin dipegang (1 sampai 3)',
      'Pengalaman mengajar (tidak wajib)',
      'Kesanggupan mengikuti seluruh program',
      'Persetujuan data dan rekaman kelas, serta tampil di tim pengajar (tidak wajib)',
      'Mahasiswa/Lulusan S1',
      'Mahasiswa/Lulusan S2',
    ]) {
      expect(diKartu('tentor', teks), findsOneWidget, reason: teks);
    }
  });

  testWidgets('data otomatis seminar: foto tidak tersalin, dan persetujuan data saja', (tester) async {
    await _pasang(tester, programSeminar());
    final kartu = find.byKey(const ValueKey('data-otomatis-peserta'));
    await ketuk(tester, find.descendant(of: kartu, matching: find.text('Data otomatis')));
    expect(find.descendant(of: kartu, matching: find.text('Foto profil (wajib ada, tetapi tidak tersalin ke pendaftaran seminar)')), findsOneWidget);
    expect(find.descendant(of: kartu, matching: find.text('Persetujuan penyimpanan data')), findsOneWidget);
    expect(find.descendant(of: kartu, matching: find.textContaining('kontrak belajar')), findsNothing);
    expect(find.descendant(of: kartu, matching: find.textContaining('Mapel')), findsNothing);
  });

  testWidgets('simpan gagal: tetap belum disimpan', (tester) async {
    final r = PerekamSimpan()..hasil = 'Terjadi kesalahan. Coba lagi.';
    await pasangLangkah(tester, (r) => LangkahPendaftaran(konteks: r.konteks(programUbah()), asalTautan: _asal), perekam: r);
    await isi(tester, _kolom('Kuota peserta (1 sampai 300)'), '100');
    await ketuk(tester, _simpan);
    expect(r.panggilan, hasLength(1));
    expect(find.text('Belum disimpan'), findsOneWidget);
  });

  testWidgets('hanya-baca: isian nonaktif dan tanpa Simpan, tautan tetap bisa disalin', (tester) async {
    await _pasang(tester, programUbah(nama: 'tampilNama lengkap dan rekaman diturunkan'), bacaSaja: true);
    expect(tester.widget<TextField>(_kolom('Kuota peserta (1 sampai 300)')).enabled, isFalse);
    expect(_simpan, findsNothing);
    expect(find.text('Salin tautan peserta'), findsOneWidget);
  });

  for (final (lebar, tinggi) in ukuranLayar) {
    for (final skala in skalaTeks) {
      testWidgets('tanpa overflow pada $lebar x $tinggi, skala teks $skala', (tester) async {
        await _pasang(tester, programUbah(), lebar: lebar, tinggi: tinggi, skala: skala);
        await isi(tester, _kolom('Kuota peserta (1 sampai 300)'), '999');
        // Kotak data otomatis ikut diukur dalam keadaan terbuka.
        await ketuk(tester, find.text('Data otomatis').first);
        // Telusuri kartu peserta bertahap sampai tombol Simpan di paling bawah, lalu kartu tentor dan fasilitator.
        await gulirKeAwal(tester);
        final h = await telusuriSemua(tester);
        expect(h.teks, containsAll([
          'Peserta',
          'Tentor',
          'Fasilitator',
          'Pendaftaran Peserta',
          'Data otomatis',
          'Izin orang tua atau wali (pendaftar di bawah 18 tahun)',
          'Pertanyaan tambahan (1 dari 15)',
          'Salin tautan peserta',
          '• Kuota harus 1 sampai 300.',
          'Simpan',
          'Belum disimpan',
        ]));
        for (final peran in ['tentor', 'fasilitator']) {
          await _bukaTab(tester, peran);
          expect(tester.takeException(), isNull);
          final s = await telusuriSemua(tester);
          final nama = peran == 'tentor' ? 'Tentor' : 'Fasilitator';
          expect(s.teks, containsAll(['Pendaftaran $nama', 'Salin tautan $peran', 'Simpan']), reason: peran);
        }
        await _pasang(tester, programSeminar(), lebar: lebar, tinggi: tinggi, skala: skala);
        final s = await telusuriSemua(tester);
        expect(s.teks, containsAll(['Pendaftaran Peserta', 'Orang yang ikut acara.', 'Kuota peserta', 'Salin tautan peserta', 'Simpan']));
        expect(s.ada('Pendaftaran Tentor'), isFalse, reason: 'seminar hanya menerima peserta');
      });
    }
  }
}
