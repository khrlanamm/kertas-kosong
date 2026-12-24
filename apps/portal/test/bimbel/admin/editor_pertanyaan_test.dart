import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/halaman/bimbel/admin/editor_pertanyaan.dart';
import 'package:portal/halaman/bimbel/admin/langkah_pendaftaran.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/bimbel/pilih_foto.dart';
import 'package:portal/layanan/bimbel/tulis_ilustrasi.dart';

import 'bantu_langkah.dart';

Finder _kolom(String label) => find.widgetWithText(TextField, label);
Finder get _simpan => find.widgetWithText(FilledButton, 'Simpan');
Finder _jenjang(String peran, String j) => find.byKey(ValueKey('jenjang-$peran-$j'));

/// Buka tab peran [peran] di langkah Pendaftaran bimbel.
Future<void> _bukaTab(WidgetTester tester, String peran) => ketuk(tester, find.byKey(ValueKey('tab-pendaftaran-$peran')));
const _asal = 'https://portal.contoh.id';
const _urlGambar = 'https://firebasestorage.googleapis.com/v0/b/contoh.appspot.com/o/pertanyaan%2Fprog%2Fgambar-abc.jpg?alt=media&token=t';

/// Pengunggah palsu: mencatat panggilan, bisa gagal atau ditahan.
class _TulisPalsu implements TulisIlustrasi {
  final List<(String, Uint8List)> panggilan = [];
  Object? galat;
  Completer<String>? tahan;

  @override
  Future<String> unggah(String pid, Uint8List data) async {
    panggilan.add((pid, data));
    if (galat != null) throw galat!;
    return tahan?.future ?? Future.value(_urlGambar);
  }
}

final _jpeg = Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0, 0, 0, 0, 0]);

Future<PerekamSimpan> _pasang(WidgetTester tester, ProgramBimbel p, {_TulisPalsu? tulis, bool bacaSaja = false, double lebar = 390, double tinggi = 844, double skala = 1}) =>
    pasangLangkah(
      tester,
      (r) => LangkahPendaftaran(konteks: r.konteks(p, bacaSaja: bacaSaja), asalTautan: _asal),
      lebar: lebar,
      tinggi: tinggi,
      skala: skala,
      tambahan: [
        tulisIlustrasiProvider.overrideWithValue(tulis ?? _TulisPalsu()),
        pilihFotoProvider.overrideWithValue(() async => (nama: 'poster.jpg', bytes: _jpeg)),
        siapkanFotoBersisiProvider.overrideWithValue((bytes, {required sisiMaks}) async => (bytes: _jpeg, lebar: sisiMaks, tinggi: sisiMaks, tipe: 'image/jpeg')),
      ],
    );

Map<dynamic, dynamic> _peran(PerekamSimpan r, String peran) => (r.panggilan.single.perubahan['pendaftaran'] as Map)[peran] as Map;

List<Map<dynamic, dynamic>> _tanya(PerekamSimpan r, [String peran = 'peserta']) => (_peran(r, peran)['pertanyaan'] as List).cast<Map<dynamic, dynamic>>();

/// Program draf tanpa pertanyaan dan tanpa jenjang di semua peran.
ProgramBimbel _tanpaJenjang({String? status}) {
  final dasar = programUbah().aturan(PeranProgram.peserta);
  return programUbah(
    timpa: {
      'status': status ?? Kontrak.statusProgramTerbit,
      'pendaftaran': {
        'peserta': {'info': dasar.info, 'pertanyaan': <Object?>[], 'jenjang': <Object?>[]},
        for (final r in const [PeranProgram.tentor, PeranProgram.fasilitator]) r.nilai: {...programUbah().aturan(r).keMapStaf(), 'jenjang': <Object?>[]},
      },
    },
  );
}

Future<void> _pilihJenis(WidgetTester tester, String label, {int kartu = 0}) async {
  await ketuk(tester, find.byType(DropdownButtonFormField<JenisPertanyaanDaftar>).at(kartu));
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

Future<void> _tambahPertanyaan(WidgetTester tester) => ketuk(tester, find.widgetWithText(OutlinedButton, 'Tambah pertanyaan').first);

void main() {
  setUpAll(siapkanLokal);

  group('status yang boleh mendaftar', () {
    testWidgets('pilihan tersimpan dalam urutan tetap, per peran', (tester) async {
      final r = await _pasang(tester, _tanpaJenjang(status: Kontrak.statusProgramDraf));
      expect(find.text('Status yang boleh mendaftar'), findsOneWidget, reason: 'satu kartu peran per tab');
      await ketuk(tester, _jenjang('peserta', 'gapYear'));
      await ketuk(tester, _jenjang('peserta', 'sma'));
      expect(find.byKey(const ValueKey('jenjang-kosong-peserta')), findsNothing);
      await _bukaTab(tester, 'tentor');
      await ketuk(tester, _jenjang('tentor', 's2'));
      await ketuk(tester, _jenjang('tentor', 's1'));
      await _bukaTab(tester, 'fasilitator');
      expect(find.byKey(const ValueKey('jenjang-kosong-fasilitator')), findsOneWidget);
      await ketuk(tester, _simpan);
      expect(_peran(r, 'peserta')['jenjang'], ['sma', 'gapYear']);
      expect(_peran(r, 'tentor')['jenjang'], ['s1', 's2']);
      expect(_peran(r, 'fasilitator')['jenjang'], isEmpty);
    });

    testWidgets('program terbit: peran yang dibuka tanpa status ditolak dengan pesan server', (tester) async {
      final r = await _pasang(tester, _tanpaJenjang());
      await ketuk(tester, _jenjang('peserta', 'sma'));
      expect(find.text('• Centang status yang boleh mendaftar sebagai peserta sebelum program diterbitkan.'), findsNothing);
      expect(find.byKey(const ValueKey('lencana-galat-tentor')), findsOneWidget);
      expect(find.byKey(const ValueKey('lencana-galat-fasilitator')), findsOneWidget);
      expect(find.byKey(const ValueKey('lencana-galat-peserta')), findsNothing);
      await ketuk(tester, _simpan);
      expect(r.panggilan, isEmpty);
      // Simpan ditolak: tab tentor (peran pertama yang bergalat) dibuka dengan daftar galatnya.
      expect(find.text('• Centang status yang boleh mendaftar sebagai tentor sebelum program diterbitkan.'), findsOneWidget);
    });

    testWidgets('seminar: hanya peserta yang dipilih; staf dikirim apa adanya', (tester) async {
      final r = await _pasang(tester, programSeminar());
      expect(find.text('Status yang boleh mendaftar'), findsOneWidget);
      await ketuk(tester, _jenjang('peserta', 's1'));
      await ketuk(tester, _simpan);
      expect(_peran(r, 'peserta')['jenjang'], ['s1']);
      expect(_peran(r, 'tentor')['jenjang'], programSeminar().aturan(PeranProgram.tentor).jenjang);
    });
  });

  group('pertanyaan', () {
    testWidgets('pilihan: opsi ditambah dan dihapus, opsi kosong ditolak, bentuk kirim sesuai kontrak', (tester) async {
      final r = await _pasang(tester, _tanpaJenjang(status: Kontrak.statusProgramDraf));
      await _tambahPertanyaan(tester);
      await _pilihJenis(tester, 'Pilihan');
      await isi(tester, _kolom('Pertanyaan peserta 1'), '  Sudah ikuti akun kami?  ');
      await isi(tester, _kolom('Keterangan peserta 1 (opsional)'), 'Ikuti dulu:\nwww.instagram.com/contoh\n');
      expect(find.text('• Pertanyaan 1: opsi 1 masih kosong.'), findsOneWidget);
      // Dua opsi adalah batas bawah: tombol hapus mati.
      expect(tester.widget<IconButton>(find.ancestor(of: find.byTooltip('Hapus opsi 1 pertanyaan 1 untuk peserta'), matching: find.byType(IconButton))).onPressed, isNull);
      await isi(tester, _kolom('Opsi 1 pertanyaan 1'), 'Sudah');
      await isi(tester, _kolom('Opsi 2 pertanyaan 1'), 'Belum');
      await ketuk(tester, find.text('Tambah opsi'));
      await ketuk(tester, find.text('Tambah opsi'));
      await isi(tester, _kolom('Opsi 3 pertanyaan 1'), 'Dibuang');
      await isi(tester, _kolom('Opsi 4 pertanyaan 1'), ' Tidak punya akun ');
      await ketuk(tester, find.byTooltip('Hapus opsi 3 pertanyaan 1 untuk peserta'));
      await ketuk(tester, _simpan);
      final q = _tanya(r).single;
      expect(q['jenis'], 'pilihan');
      expect(q['label'], 'Sudah ikuti akun kami?');
      expect(q['keterangan'], 'Ikuti dulu:\nwww.instagram.com/contoh');
      expect(q['maks'], isNull);
      expect(q['banyak'], isFalse);
      expect(q['tampilJika'], isNull);
      expect(q['ilustrasi'], isNull);
      final opsi = (q['opsi'] as List).cast<Map<dynamic, dynamic>>();
      expect([for (final o in opsi) o['label']], ['Sudah', 'Belum', 'Tidak punya akun']);
      expect({for (final o in opsi) o['id']}, hasLength(3));
      for (final o in opsi) {
        expect(o['id'], matches(RegExp(Kontrak.polaIdPertanyaan)));
      }
    });

    testWidgets('pertanyaan dan opsi yang ditempel tidak dipotong: kolomnya menulis kelebihannya dan Simpan ditahan', (tester) async {
      final r = await _pasang(tester, _tanpaJenjang(status: Kontrak.statusProgramDraf));
      await _tambahPertanyaan(tester);
      await _pilihJenis(tester, 'Pilihan');
      for (final (label, maks) in [('Pertanyaan peserta 1', Kontrak.batasKabarLabelMaks), ('Opsi 1 pertanyaan 1', Kontrak.batasKabarOpsiLabelMaks)]) {
        TextField kolom() => tester.widget<TextField>(_kolom(label));
        await isi(tester, _kolom(label), 'x' * (maks + 100));
        expect(kolom().controller!.text, hasLength(maks + 100), reason: label);
        expect(kolom().decoration!.errorText, 'Kelebihan 100 karakter. Paling banyak $maks.', reason: label);
        expect(kolom().decoration!.errorMaxLines, 3, reason: label);
      }
      expect(find.text('• Pertanyaan 1: tulis pertanyaannya, paling banyak ${Kontrak.batasKabarLabelMaks} karakter.'), findsOneWidget);
      expect(find.text('• Pertanyaan 1: opsi 1 paling banyak ${Kontrak.batasKabarOpsiLabelMaks} karakter.'), findsOneWidget);
      await ketuk(tester, _simpan);
      expect(r.panggilan, isEmpty);
      await isi(tester, _kolom('Pertanyaan peserta 1'), 'x' * Kontrak.batasKabarLabelMaks);
      expect(tester.widget<TextField>(_kolom('Pertanyaan peserta 1')).decoration!.errorText, isNull);
    });

    testWidgets('urutan bisa dinaikkan dan diturunkan, isian ikut pindah', (tester) async {
      final r = await _pasang(tester, _tanpaJenjang(status: Kontrak.statusProgramDraf));
      await _tambahPertanyaan(tester);
      await _tambahPertanyaan(tester);
      await isi(tester, _kolom('Pertanyaan peserta 1'), 'Pertama');
      await isi(tester, _kolom('Pertanyaan peserta 2'), 'Kedua');
      await ketuk(tester, find.byTooltip('Turunkan pertanyaan 1 untuk peserta'));
      expect(tester.widget<TextField>(_kolom('Pertanyaan peserta 1')).controller!.text, 'Kedua');
      await ketuk(tester, _simpan);
      expect([for (final q in _tanya(r)) q['label']], ['Kedua', 'Pertama']);
    });

    testWidgets('paling banyak lima unggahan: jenis unggahan dimatikan untuk pertanyaan keenam', (tester) async {
      await _pasang(tester, programUbah(nama: 'lima belas pertanyaan, lima di antaranya unggahan'));
      expect(find.textContaining('5 dari 5 pertanyaan unggahan.'), findsOneWidget);
      final pilihan = tester.widgetList<DropdownButtonFormField<JenisPertanyaanDaftar>>(find.byType(DropdownButtonFormField<JenisPertanyaanDaftar>)).toList();
      final bukanUnggahan = pilihan.indexWhere((d) => !d.initialValue!.unggahan);
      await ketuk(tester, find.byType(DropdownButtonFormField<JenisPertanyaanDaftar>).at(bukanUnggahan));
      expect(find.text('Unggah gambar (sudah 5)'), findsWidgets);
      expect(find.text('Unggah PDF (sudah 5)'), findsWidgets);
    });

    testWidgets('gambar penjelas: diunggah ke program ini, tampil, ikut tersimpan, dan bisa dihapus', (tester) async {
      final tulis = _TulisPalsu();
      final p = _tanpaJenjang(status: Kontrak.statusProgramDraf);
      final r = await _pasang(tester, p, tulis: tulis);
      await _tambahPertanyaan(tester);
      await isi(tester, _kolom('Pertanyaan peserta 1'), 'Unggah bukti');
      await _pilihJenis(tester, 'Unggah gambar');
      await ketuk(tester, find.text('Tambah gambar'));
      expect(tulis.panggilan.single.$1, p.id);
      expect(find.text('Gambar penjelas terpasang.'), findsOneWidget);
      expect(find.text('Ganti gambar'), findsOneWidget);
      await ketuk(tester, _simpan);
      final q = _tanya(r).single;
      expect(q['jenis'], 'gambar');
      expect(q['ilustrasi'], _urlGambar);
      expect(q['ilustrasi'], matches(RegExp(Kontrak.polaUrlIlustrasi)));
      expect(q['opsi'], isEmpty);
      expect(q['maks'], isNull);

      await ketuk(tester, find.text('Hapus gambar'));
      expect(find.text('Tambah gambar'), findsOneWidget);
      await ketuk(tester, _simpan);
      expect((((r.panggilan.last.perubahan['pendaftaran'] as Map)['peserta'] as Map)['pertanyaan'] as List).single['ilustrasi'], isNull);
    });

    testWidgets('selama mengunggah tidak bisa disimpan; galat unggah tampil di pertanyaannya', (tester) async {
      final tulis = _TulisPalsu()..tahan = Completer<String>();
      final r = await _pasang(tester, _tanpaJenjang(status: Kontrak.statusProgramDraf), tulis: tulis);
      await _tambahPertanyaan(tester);
      await isi(tester, _kolom('Pertanyaan peserta 1'), 'Unggah bukti');
      await tester.ensureVisible(find.text('Tambah gambar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tambah gambar'));
      await tester.pump();
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      await tester.ensureVisible(_simpan);
      await tester.pump();
      await tester.tap(_simpan);
      await tester.pump();
      expect(find.text('Tunggu sampai gambar selesai diunggah.'), findsOneWidget);
      expect(r.panggilan, isEmpty);
      tulis.tahan!.completeError(const GalatBimbel(kode: 'unavailable', pesan: 'Unggahan gagal. Coba lagi.'));
      await tester.pumpAndSettle();
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.text('• Unggahan gagal. Coba lagi.'), findsOneWidget);
      expect(find.text('Tambah gambar'), findsOneWidget);
    });

    testWidgets('hanya-baca: jenis, gambar, urutan, dan status tidak bisa diubah', (tester) async {
      await _pasang(tester, programUbah(), bacaSaja: true);
      expect(tester.widget<CheckboxListTile>(_jenjang('peserta', 'sma')).onChanged, isNull);
      expect(tester.widget<DropdownButtonFormField<JenisPertanyaanDaftar>>(find.byType(DropdownButtonFormField<JenisPertanyaanDaftar>).first).onChanged, isNull);
      expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Tambah gambar').first).onPressed, isNull);
    });

    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('tanpa overflow dengan semua jenis pertanyaan: ${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
          await _pasang(tester, programUbah(nama: 'seminar dengan jenjang dan semua jenis pertanyaan'), lebar: lebar, tinggi: tinggi, skala: skala);
          expect(tester.takeException(), isNull);
          final gulir = find.byType(Scrollable).first;
          for (var i = 0; i < 12; i++) {
            await tester.drag(gulir, const Offset(0, -500));
            await tester.pump();
          }
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  test('jalur gambar penjelas sesuai bentuk yang diterima server dan rules', () {
    expect(jalurIlustrasi('prog-1', 'image/png'), matches(RegExp(r'^pertanyaan/prog-1/gambar-[a-z0-9]{8}\.png$')));
    expect(jalurIlustrasi('prog-1', 'image/webp'), endsWith('.webp'));
    expect(jalurIlustrasi('prog-1', 'image/jpeg'), endsWith('.jpg'));
    expect(jalurIlustrasi('prog-1', 'image/jpeg'), isNot(jalurIlustrasi('prog-1', 'image/jpeg')));
  });

  group('galatDaftarTanya', () {
    EditTanya tanya({String label = 'Label', JenisPertanyaanDaftar jenis = JenisPertanyaanDaftar.teks, String keterangan = '', String maks = '300', List<String> opsi = const []}) {
      final q = EditTanya.baru()..gantiJenis(jenis);
      q.label.text = label;
      q.keterangan.text = keterangan;
      q.maks.text = maks;
      for (var i = 0; i < opsi.length; i++) {
        if (i >= q.opsi.length) q.tambahOpsi();
        q.opsi[i].label.text = opsi[i];
      }
      addTearDown(q.dispose);
      return q;
    }

    test('batas sama dengan server', () {
      expect(galatDaftarTanya([tanya(maks: '${Kontrak.batasPendaftaranTeksMaks}', keterangan: 'a' * Kontrak.batasPendaftaranKeteranganMaks)]), isEmpty);
      expect(galatDaftarTanya([tanya(label: '  ')]), hasLength(1));
      expect(galatDaftarTanya([tanya(label: 'a' * 201)]), hasLength(1));
      // Panjang dihitung UTF-16 seperti di server: 101 emoji = 202.
      expect(galatDaftarTanya([tanya(label: '😀' * 101)]), hasLength(1));
      expect(galatDaftarTanya([tanya(keterangan: 'a' * (Kontrak.batasPendaftaranKeteranganMaks + 1))]), hasLength(1));
      expect(galatDaftarTanya([tanya(maks: '0')]), hasLength(1));
      expect(galatDaftarTanya([tanya(maks: '${Kontrak.batasPendaftaranTeksMaks + 1}')]), hasLength(1));
      expect(galatDaftarTanya([tanya(jenis: JenisPertanyaanDaftar.pilihan, opsi: ['Ya', 'a' * 101])]), ['Pertanyaan 1: opsi 2 paling banyak 100 karakter.']);
      final lima = [for (var i = 0; i < 5; i++) tanya(jenis: JenisPertanyaanDaftar.berkas)];
      expect(galatDaftarTanya(lima), isEmpty);
      expect(galatDaftarTanya([...lima, tanya(jenis: JenisPertanyaanDaftar.gambar)]), ['Paling banyak 5 pertanyaan unggahan per peran.']);
    });

    test('opsi dibatasi dua puluh', () {
      final q = tanya(jenis: JenisPertanyaanDaftar.pilihan);
      for (var i = 0; i < 30; i++) {
        q.tambahOpsi();
      }
      expect(q.opsi, hasLength(Kontrak.batasPendaftaranOpsiMaks));
    });
  });
}
