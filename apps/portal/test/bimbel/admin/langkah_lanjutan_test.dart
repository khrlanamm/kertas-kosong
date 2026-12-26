import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart' show PendaftarProgram;
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show StatusPendaftar;
import 'package:portal/halaman/bimbel/admin/langkah_lanjutan.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/bantu_seminar.dart' show pendaftarSeminar, seminarContoh;
import '../bantu/fixture_bimbel.dart' show idProgramContoh;
import 'bantu_langkah.dart';
import '../bantu/bantu_telusur.dart';

Finder _tombol(String teks) => find.ancestor(of: find.text(teks), matching: find.bySubtype<ButtonStyleButton>());
Finder dalamDialog(String teks) => find.descendant(of: find.byType(AlertDialog), matching: find.textContaining(teks));
bool _aktif(WidgetTester tester, String teks) => tester.widget<ButtonStyleButton>(_tombol(teks)).onPressed != null;
final _akhirProgram = DateTime.utc(2027, 6, 1);
final _sebelumAkhir = DateTime.utc(2027, 3, 20);

Future<PerekamSimpan> _pasang(
  WidgetTester tester,
  ProgramBimbel p, {
  FakeFungsiBimbel? fungsi,
  FakeRepoBimbel? repo,
  PerekamSimpan? perekam,
  bool bacaSaja = false,
  DateTime? sekarang,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1,
}) => pasangLangkah(
  tester,
  (r) => LangkahLanjutan(konteks: r.konteks(p, bacaSaja: bacaSaja)),
  fungsi: fungsi,
  repo: repo,
  perekam: perekam,
  sekarang: sekarang ?? _akhirProgram,
  lebar: lebar,
  tinggi: tinggi,
  skala: skala,
);

ProgramBimbel get _terbitAsli => programUbah(timpa: {'uji': false, 'status': 'terbit'});
ProgramBimbel get _selesaiAsli => programUbah(timpa: {'uji': false, 'status': 'selesai'});

void main() {
  setUpAll(siapkanLokal);

  group('aturan layak hapus', () {
    test('uji selalu layak; draf kosong layak; selain itu perlu selesai atau dihapus dengan data dibersihkan', () {
      expect(layakDihapus(programUbah()), isTrue);
      expect(layakDihapus(_terbitAsli), isFalse);
      expect(layakDihapus(programUbah(timpa: {'uji': false, 'status': 'selesai'})), isFalse);
      expect(layakDihapus(programUbah(timpa: {'uji': false, 'status': 'selesai', 'dataDihapus': ts(DateTime.utc(2029, 1, 1))})), isTrue);
      expect(layakDihapus(programUbah(timpa: {'uji': false, 'status': 'terbit', 'dataDihapus': ts(DateTime.utc(2029, 1, 1))})), isFalse);
      expect(alasanBelumLayakDihapus(_terbitAsli), contains('setelah selesai'));
      expect(alasanBelumLayakDihapus(programUbah(timpa: {'uji': false, 'status': 'selesai'})), contains('belum dibersihkan'));
      expect(alasanBelumLayakDihapus(programUbah()), isNull);
    });

    test('selesai: alasan menyebut dari kapan 24 bulan dihitung, bimbel dari tanggal berakhir dan seminar dari penutupan (A-219)', () {
      const awal = 'Program sudah selesai, tetapi data pesertanya belum dibersihkan otomatis oleh sistem (sekitar 24 bulan setelah';
      expect(alasanBelumLayakDihapus(programUbah(timpa: {'uji': false, 'status': 'selesai'})), '$awal berakhir).');
      final seminar = programUbah(nama: 'seminar lama dengan kuota besar', timpa: {'uji': false, 'status': 'selesai'});
      expect(alasanBelumLayakDihapus(seminar), '$awal pendaftaran atau absennya ditutup, mana yang lebih akhir).');
    });

    test('draf non-uji: layak hanya selama ketiga penghitung nol (A-78)', () {
      final kosong = programUbah(timpa: {'uji': false, 'status': 'draf', 'jumlahPendaftar': 0, 'jumlahTentor': 0, 'jumlahFasilitator': 0});
      expect(layakDihapus(kosong), isTrue);
      expect(alasanBelumLayakDihapus(kosong), isNull);
      for (final kunci in ['jumlahPendaftar', 'jumlahTentor', 'jumlahFasilitator']) {
        final berisi = programUbah(timpa: {'uji': false, 'status': 'draf', 'jumlahPendaftar': 0, 'jumlahTentor': 0, 'jumlahFasilitator': 0, kunci: 1});
        expect(layakDihapus(berisi), isFalse, reason: kunci);
        expect(alasanBelumLayakDihapus(berisi), contains('sudah punya pendaftar'), reason: kunci);
      }
    });

    test('program terbit tidak layak walau penghitung nol', () {
      expect(layakDihapus(programUbah(timpa: {'uji': false, 'status': 'terbit', 'jumlahPendaftar': 0, 'jumlahTentor': 0, 'jumlahFasilitator': 0})), isFalse);
    });
  });

  testWidgets('draf: Terbitkan meminta konfirmasi lalu mengirim status terbit', (tester) async {
    final r = await _pasang(tester, programDraf());
    expect(find.text('Status sekarang:'), findsOneWidget);
    expect(_tombol('Kembalikan ke draf'), findsNothing);
    await ketuk(tester, _tombol('Terbitkan'));
    expect(find.text('Terbitkan program?'), findsOneWidget);
    await ketuk(tester, find.text('Batal'));
    expect(r.panggilan, isEmpty);
    await ketuk(tester, _tombol('Terbitkan'));
    await ketuk(tester, find.widgetWithText(FilledButton, 'Terbitkan').last);
    expect(r.panggilan.single.perubahan, {'status': 'terbit'});
    expect(r.panggilan.single.diam, isTrue);
    expect(find.text('Program diterbitkan.'), findsOneWidget);
  });

  testWidgets('tanggal yang sudah lewat disebut di konfirmasi Terbitkan, dan program tetap bisa diterbitkan', (tester) async {
    final r = await _pasang(tester, programDraf(), sekarang: DateTime.utc(2027, 5));
    await ketuk(tester, _tombol('Terbitkan'));
    expect(dalamDialog('Program sudah berakhir sejak 26 April 2027, jadi tidak ada yang bisa mendaftar atau absen. Periksa tahunnya.'), findsOneWidget);
    await ketuk(tester, find.widgetWithText(FilledButton, 'Terbitkan').last);
    expect(r.panggilan.single.perubahan, {'status': 'terbit'});
  });

  testWidgets('konfirmasi Terbitkan seminar menyebut pendaftaran yang sudah tutup; sebelum tutup tidak', (tester) async {
    final seminar = programUbah(nama: 'seminar lama dengan kuota besar', timpa: {'status': 'draf'});
    await _pasang(tester, seminar, sekarang: DateTime.utc(2027, 2, 21));
    await ketuk(tester, _tombol('Terbitkan'));
    expect(dalamDialog('Pendaftaran peserta sudah ditutup sejak 20 Februari 2027.'), findsOneWidget);
    await _pasang(tester, seminar, sekarang: DateTime.utc(2027, 2, 20));
    await ketuk(tester, _tombol('Terbitkan'));
    expect(find.text('Terbitkan program?'), findsOneWidget);
    expect(dalamDialog('sudah ditutup'), findsNothing);
  });

  testWidgets('terbit ditolak: dialog menampilkan pesan server dan blokir dari kesiapan', (tester) async {
    final fungsi = FakeFungsiBimbel()
      ..atur(Kontrak.callableKelolaProgram, {
        'tahap': 'terbit',
        'blokir': [
          {'kode': 'pertemuan', 'pesan': 'Pertemuan belum dibuat.', 'langkah': 'struktur'},
        ],
        'peringatan': [],
      }, aksi: Kontrak.aksiKelolaProgramKesiapan);
    final r = PerekamSimpan()..hasil = 'Program belum siap diterbitkan.';
    await _pasang(tester, programDraf(), fungsi: fungsi, perekam: r);
    await ketuk(tester, _tombol('Terbitkan'));
    await ketuk(tester, find.widgetWithText(FilledButton, 'Terbitkan').last);
    expect(find.text('Program belum bisa diterbitkan'), findsOneWidget);
    expect(find.text('Program belum siap diterbitkan.'), findsOneWidget);
    expect(find.text('• Pertemuan belum dibuat.'), findsOneWidget);
    await ketuk(tester, find.text('Mengerti'));
    expect(find.text('Program belum bisa diterbitkan'), findsNothing);
  });

  testWidgets('terbit ditolak karena konflik: tidak memanggil kesiapan', (tester) async {
    final fungsi = FakeFungsiBimbel();
    final r = PerekamSimpan()..hasil = 'Data sudah diubah orang lain. Muat ulang.';
    await _pasang(tester, programDraf(), fungsi: fungsi, perekam: r);
    await ketuk(tester, _tombol('Terbitkan'));
    await ketuk(tester, find.widgetWithText(FilledButton, 'Terbitkan').last);
    expect(find.text('Data sudah diubah orang lain. Muat ulang.'), findsOneWidget);
    expect(fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramKesiapan), isEmpty);
  });

  group('dialog penolakan terbit di dalam editor (A-209)', () {
    const kuotaPeserta = 'Kuota peserta harus bilangan bulat 1 sampai 300.';
    const kuotaTentor = 'Kuota tentor harus bilangan bulat 1 sampai 300.';
    const jenjangPeserta = 'Centang status yang boleh mendaftar sebagai peserta sebelum program diterbitkan.';
    final judulDialog = find.text('Program belum bisa diterbitkan');

    /// Editor di dalam AdminShell seperti aplikasi asli: halamannya di navigator bersarang, dialognya di navigator akar.
    /// [kesiapan] null: panggilan `kesiapan` gagal.
    Future<GoRouter> tolak(WidgetTester tester, ProgramBimbel p, {required String pesan, List<(String, String)>? kesiapan = const []}) async {
      final repo = FakeRepoBimbel()
        ..isiProgram(p.id, p)
        ..isiProgramAdmin([p])
        ..isiPertemuan(p.id, const []);
      final fungsi = fungsiEditor()..aturGalat(Kontrak.callableKelolaProgram, GalatBimbel(kode: 'invalid-argument', pesan: pesan), aksi: Kontrak.aksiKelolaProgramSimpan);
      if (kesiapan == null) {
        fungsi.aturGalat(Kontrak.callableKelolaProgram, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau), aksi: Kontrak.aksiKelolaProgramKesiapan);
      } else {
        fungsi.atur(Kontrak.callableKelolaProgram, {
          'tahap': 'terbit',
          'blokir': [for (final (kode, pesan) in kesiapan) {'kode': kode, 'pesan': pesan, 'langkah': 'pendaftaran'}],
          'peringatan': [{'kode': 'panduanPeserta', 'pesan': 'Panduan untuk peserta belum diisi.', 'langkah': 'pendaftaran'}],
        }, aksi: Kontrak.aksiKelolaProgramKesiapan);
      }
      final router = await pasangAdmin(tester, repo: repo, fungsi: fungsi, lokasi: '/admin/program/${p.id}?tab=lanjutan', shell: true);
      await ketuk(tester, _tombol('Terbitkan'));
      await ketuk(tester, find.widgetWithText(FilledButton, 'Terbitkan').last);
      expect(judulDialog, findsOneWidget);
      return router;
    }

    ProgramBimbel tanpaJenjang() => programDraf(timpa: {
      'kuota': null,
      'pendaftaran': {'peserta': {'info': ''}},
    });

    for (final (jenis, p) in [
      ('bimbel', programDraf()),
      ('seminar', programUbah(nama: 'seminar lama dengan kuota besar', timpa: {'status': 'draf'})),
    ]) {
      testWidgets('$jenis: Mengerti hanya menutup dialog, editor dan langkahnya tetap terbuka', (tester) async {
        final router = await tolak(tester, p, pesan: jenjangPeserta);
        await ketuk(tester, find.text('Mengerti'));
        expect(judulDialog, findsNothing);
        expect(router.state.uri.toString(), '/admin/program/${p.id}?tab=lanjutan');
        expect(find.text('Status program'), findsOneWidget);
      });
    }

    testWidgets('memuat semua penghalang seperti di panel, tiap kalimat sekali, tanpa peringatan', (tester) async {
      await tolak(tester, tanpaJenjang(), pesan: 'Program belum siap diterbitkan: $kuotaPeserta', kesiapan: [('kuotaPeserta', kuotaPeserta)]);
      Finder diDialog(String teks) => find.descendant(of: find.byType(AlertDialog), matching: find.textContaining(teks));
      expect(diDialog(kuotaPeserta), findsOneWidget);
      expect(find.text('• $kuotaPeserta'), findsOneWidget);
      expect(find.text('• $jenjangPeserta'), findsOneWidget);
      expect(diDialog('Panduan untuk peserta'), findsNothing);
      expect(diDialog('Program belum siap diterbitkan'), findsNothing);
    });

    testWidgets('tombol Buka membuka langkah dan tab penghalang pertama', (tester) async {
      final p = programDraf();
      final router = await tolak(tester, p, pesan: kuotaTentor, kesiapan: [('kuotaTentor', kuotaTentor)]);
      await ketuk(tester, find.widgetWithText(FilledButton, 'Buka Pendaftaran'));
      expect(judulDialog, findsNothing);
      expect(router.state.uri.queryParameters, {'tab': 'pendaftaran', 'bagian': 'tentor'});
      expect(find.text('Pendaftaran Tentor'), findsOneWidget);
    });

    testWidgets('kesiapan gagal diambil: pesan server tetap tampil, jenjang yang kosong tetap disebut', (tester) async {
      const lain = 'Program belum siap diterbitkan: Pertemuan belum dibuat.';
      await tolak(tester, programDraf(), pesan: lain, kesiapan: null);
      expect(find.text(lain), findsOneWidget);
      expect(find.text('Yang perlu dibereskan dulu:'), findsNothing);
      expect(find.textContaining('Buka '), findsNothing);
      await ketuk(tester, find.text('Mengerti'));

      await tolak(tester, tanpaJenjang(), pesan: lain, kesiapan: null);
      expect(find.text(lain), findsOneWidget);
      expect(find.text('• $jenjangPeserta'), findsOneWidget);
    });
  });

  testWidgets('terbit dengan pendaftar: tidak bisa kembali ke draf dan alasannya tampil', (tester) async {
    await _pasang(tester, programUbah(timpa: {'jumlahPendaftar': 4}));
    expect(find.text('Sudah ada pendaftar, jadi program tidak bisa dikembalikan ke draf.'), findsOneWidget);
    expect(_aktif(tester, 'Kembalikan ke draf'), isFalse);
  });

  testWidgets('terbit tanpa pendaftar: kembali ke draf setelah konfirmasi', (tester) async {
    final r = await _pasang(tester, programUbah());
    expect(_aktif(tester, 'Kembalikan ke draf'), isTrue);
    await ketuk(tester, _tombol('Kembalikan ke draf'));
    expect(find.text('Kembalikan ke draf?'), findsOneWidget);
    await ketuk(tester, find.widgetWithText(FilledButton, 'Kembalikan ke draf'));
    expect(r.panggilan.single.perubahan, {'status': 'draf'});
    expect(find.text('Program dikembalikan ke draf.'), findsOneWidget);
  });

  testWidgets('tandai selesai: ditolak sebelum fase terakhir selesai (bukan uji) dengan alasan', (tester) async {
    await _pasang(tester, _terbitAsli, sekarang: _sebelumAkhir);
    expect(_aktif(tester, 'Tandai selesai'), isFalse);
    expect(
      find.text(
        'Program belum melewati fase terakhir (11 April 2027). Bila ingin menutup lebih awal, ubah dulu tanggal selesai fase terakhir di langkah '
        'Struktur menjadi sebelum hari ini.',
      ),
      findsOneWidget,
    );
  });

  group('dialog Tandai selesai menyebut akibatnya (A-210)', () {
    final seminar = programUbah(nama: 'seminar lama dengan kuota besar', timpa: {'waktuAcara': 'Sabtu, 6 Maret 2027'});

    Future<void> buka(WidgetTester tester, ProgramBimbel p, {List<PendaftarProgram>? pendaftar}) async {
      final repo = FakeRepoBimbel();
      if (pendaftar != null) repo.isiPendaftarProgram(p.id, pendaftar);
      await _pasang(tester, p, repo: repo);
      await ketuk(tester, _tombol('Tandai selesai'));
      expect(find.text('Tandai program selesai?'), findsOneWidget);
    }

    testWidgets('bimbel: yang masih bisa diatur, peringkat akhir, dan abstrak yang belum ditinjau', (tester) async {
      await buka(tester, _terbitAsli);
      expect(dalamDialog('Program yang selesai tidak bisa dibuka lagi.'), findsOneWidget);
      expect(dalamDialog('Kabar, formulir, dan sertifikat tetap bisa diatur.'), findsOneWidget);
      expect(dalamDialog('Peserta tetap bisa melihat peringkat akhir.'), findsOneWidget);
      expect(dalamDialog('Abstrak yang belum ditinjau sesudah ini hanya bisa ditinjau admin, dari layar QR pertemuannya.'), findsOneWidget);
      expect(dalamDialog('Absen yang masih dibuka'), findsNothing);
      expect(dalamDialog('Waktu acara'), findsNothing);
      expect(dalamDialog('menunggu keputusan'), findsNothing);
    });

    testWidgets('seminar: absen ikut ditutup dan waktu acaranya disebut; tanpa kalimat bimbel', (tester) async {
      await buka(tester, seminar);
      expect(dalamDialog('Kabar, formulir, dan sertifikat tetap bisa diatur.'), findsOneWidget);
      expect(dalamDialog('Absen yang masih dibuka ikut ditutup; daftar hadir masih bisa diperbaiki.'), findsOneWidget);
      expect(dalamDialog('Waktu acara seminar ini: Sabtu, 6 Maret 2027.'), findsOneWidget);
      expect(dalamDialog('peringkat'), findsNothing);
      expect(dalamDialog('Abstrak'), findsNothing);
    });

    testWidgets('seminar tanpa waktu acara: kalimat waktunya tidak ada', (tester) async {
      await buka(tester, programUbah(nama: 'seminar lama dengan kuota besar', timpa: {'waktuAcara': ''}));
      expect(dalamDialog('Absen yang masih dibuka ikut ditutup'), findsOneWidget);
      expect(dalamDialog('Waktu acara'), findsNothing);
    });

    for (final (jenis, p) in [('bimbel', _terbitAsli), ('seminar', seminar)]) {
      testWidgets('$jenis: jumlah pendaftar yang menunggu disebut hanya bila ada', (tester) async {
        final menunggu = [
          for (final i in [1, 2]) pendaftarSeminar(uid: 'uid-$i', nama: 'Pendaftar $i', status: StatusPendaftar.menunggu),
        ];
        final diterima = pendaftarSeminar(uid: 'uid-3', nama: 'Pendaftar 3');
        await buka(tester, p, pendaftar: [...menunggu, diterima]);
        expect(dalamDialog('Masih ada 2 pendaftar yang menunggu keputusan. Sesudah ini mereka tidak bisa diterima lagi.'), findsOneWidget);
        await buka(tester, p, pendaftar: [diterima]);
        expect(dalamDialog('menunggu keputusan'), findsNothing);
      });
    }
  });

  testWidgets('tandai selesai: harus mengetik judul, lalu mengirim status dan konfirmasi', (tester) async {
    final r = await _pasang(tester, _terbitAsli);
    expect(_aktif(tester, 'Tandai selesai'), isTrue);
    await ketuk(tester, _tombol('Tandai selesai'));
    expect(find.text('Tandai program selesai?'), findsOneWidget);
    final ya = find.widgetWithText(FilledButton, 'Tandai selesai').last;
    expect(tester.widget<FilledButton>(ya).onPressed, isNull);
    await tester.enterText(find.byType(TextField).last, 'judul salah');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(ya).onPressed, isNull);
    await tester.enterText(find.byType(TextField).last, 'Bimbel UTBK Angkatan Contoh');
    await tester.pumpAndSettle();
    await tester.tap(ya);
    await tester.pumpAndSettle();
    expect(r.panggilan.single.perubahan, {'status': 'selesai'});
    expect(r.panggilan.single.konfirmasi, 'Bimbel UTBK Angkatan Contoh');
    expect(find.text('Program ditandai selesai.'), findsOneWidget);
  });

  testWidgets('program uji boleh ditandai selesai kapan saja', (tester) async {
    await _pasang(tester, programUbah(), sekarang: _sebelumAkhir);
    expect(_aktif(tester, 'Tandai selesai'), isTrue);
  });

  testWidgets('selesai: tanpa tombol status; salin tetap ada; hapus belum layak dengan alasan', (tester) async {
    final selesai = programUbah(timpa: {'uji': false, 'status': 'selesai'});
    await _pasang(tester, selesai, bacaSaja: true);
    expect(find.text('Program sudah selesai. Statusnya tidak bisa diubah lagi.'), findsOneWidget);
    expect(_tombol('Terbitkan'), findsNothing);
    expect(_tombol('Tandai selesai'), findsNothing);
    expect(_tombol('Salin program'), findsOneWidget);
    expect(_tombol('Hapus program'), findsNothing);
    expect(find.textContaining('data pesertanya belum dibersihkan'), findsOneWidget);
  });

  testWidgets('salin program: dialog lalu membuka program hasil salinan', (tester) async {
    final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaProgram, {'programId': 'salinan-9'}, aksi: Kontrak.aksiKelolaProgramSalin);
    await _pasang(tester, programUbah(), fungsi: fungsi);
    await ketuk(tester, _tombol('Salin program'));
    await ketuk(tester, find.widgetWithText(FilledButton, 'Salin'));
    final p = fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramSalin).single;
    expect(p.data['sumberId'], idProgramContoh);
    expect(find.text('Editor palsu salinan-9'), findsOneWidget);
  });

  group('dialog Salin program (A-210)', () {
    const tidakIkut = 'Pesan penerimaan, kabar, dan templat nomor sertifikat juga tidak ikut disalin; isi lagi di langkah Pendaftaran, Kabar, dan Sertifikat.';
    const jadiSungguhan = 'Salinan ini menjadi program sungguhan dan tampil ke semua akun setelah diterbitkan.';
    const tanggalLewat = 'Tanggal mulai fase 1 ini sudah lewat. Periksa tahunnya.';
    final centangUji = find.widgetWithText(CheckboxListTile, 'Program uji coba (bisa dihapus bersih)');

    Future<FakeFungsiBimbel> buka(WidgetTester tester, ProgramBimbel p, {FakeFungsiBimbel? fungsi, DateTime? sekarang}) async {
      final f = fungsi ?? (FakeFungsiBimbel()..atur(Kontrak.callableKelolaProgram, {'programId': 'salinan-9'}, aksi: Kontrak.aksiKelolaProgramSalin));
      await _pasang(tester, p, fungsi: f, sekarang: sekarang);
      await ketuk(tester, _tombol('Salin program'));
      return f;
    }

    Map<Object?, Object?> terkirim(FakeFungsiBimbel f) => f.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramSalin).single.data;

    testWidgets('menyebut yang tidak ikut disalin dan yang perlu diperiksa, di kartu dan di dialognya', (tester) async {
      await buka(tester, _terbitAsli);
      expect(find.textContaining(tidakIkut), findsNWidgets(2));
      expect(dalamDialog(tidakIkut), findsOneWidget);
      expect(dalamDialog('Deskripsi, panduan, dan info pendaftar disalin apa adanya. Periksa tahun dan tautan grup di dalamnya.'), findsOneWidget);
    });

    testWidgets('sumber uji: salinannya ikut uji', (tester) async {
      final f = await buka(tester, programUbah());
      expect(tester.widget<CheckboxListTile>(centangUji).value, isTrue);
      expect(dalamDialog('Pilihan ini tidak bisa diubah setelah program dibuat.'), findsOneWidget);
      expect(find.text(jadiSungguhan), findsNothing);
      await ketuk(tester, find.widgetWithText(FilledButton, 'Salin'));
      expect(terkirim(f)['uji'], isTrue);
    });

    testWidgets('sumber uji dengan centang dilepas: peringatan tampil dan salinannya program sungguhan', (tester) async {
      final f = await buka(tester, programUbah());
      await ketuk(tester, centangUji);
      expect(find.text(jadiSungguhan), findsOneWidget);
      await ketuk(tester, find.widgetWithText(FilledButton, 'Salin'));
      expect(terkirim(f)['uji'], isFalse);
    });

    testWidgets('sumber bukan uji: centangnya kosong, tanpa peringatan', (tester) async {
      final f = await buka(tester, _terbitAsli);
      expect(tester.widget<CheckboxListTile>(centangUji).value, isFalse);
      expect(find.text(jadiSungguhan), findsNothing);
      await ketuk(tester, find.widgetWithText(FilledButton, 'Salin'));
      expect(terkirim(f)['uji'], isFalse);
    });

    testWidgets('tanggal mulai yang sudah lewat diperingatkan menurut hari WIB, dan tetap bisa disalin', (tester) async {
      // Tanggal bawaannya 28 Februari 2028: 364 hari sesudah fase 1 program contoh. Hari itu berakhir pukul 17.00 UTC.
      await buka(tester, _terbitAsli, sekarang: DateTime.utc(2028, 2, 28, 16, 59));
      expect(find.text(tanggalLewat), findsNothing);
      final f = await buka(tester, _terbitAsli, sekarang: DateTime.utc(2028, 2, 28, 17));
      expect(find.text(tanggalLewat), findsOneWidget);
      await ketuk(tester, find.widgetWithText(FilledButton, 'Salin'));
      expect(terkirim(f)['mulaiFase1Baru'], '2028-02-28');
    });

    testWidgets('ketukan di luar dialog menutupnya, tetapi tidak selagi menyalin; sesudah selesai salinannya dibuka', (tester) async {
      final judul = find.widgetWithText(TextField, 'Judul program baru');
      await buka(tester, _terbitAsli);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(judul, findsNothing);

      final fungsi = FakeFungsiBimbel();
      final tahan = fungsi.tahan(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramSalin);
      await buka(tester, _terbitAsli, fungsi: fungsi);
      await tester.tap(find.widgetWithText(FilledButton, 'Salin'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(judul, findsOneWidget);
      tahan.complete({'programId': 'salinan-9'});
      await tester.pumpAndSettle();
      expect(find.text('Editor palsu salinan-9'), findsOneWidget);
    });
  });

  testWidgets('isi data contoh: hanya program uji; mengirim jumlah dan melaporkan hasil', (tester) async {
    final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaProgram, {'dibuat': 25}, aksi: Kontrak.aksiKelolaProgramIsiDataUji);
    await _pasang(tester, programUbah(), fungsi: fungsi);
    await ketuk(tester, _tombol('Isi data contoh'));
    await tester.enterText(find.widgetWithText(TextField, 'Jumlah data contoh'), '500');
    await ketuk(tester, find.widgetWithText(FilledButton, 'Isi data'));
    expect(find.text('Isi angka 1 sampai 300.'), findsOneWidget);
    expect(fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramIsiDataUji), isEmpty);
    await tester.enterText(find.widgetWithText(TextField, 'Jumlah data contoh'), '25');
    await ketuk(tester, find.widgetWithText(FilledButton, 'Isi data'));
    expect(fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramIsiDataUji).single.data['jumlah'], 25);
    expect(find.text('25 data contoh dibuat.'), findsOneWidget);

    await _pasang(tester, _terbitAsli);
    expect(_tombol('Isi data contoh'), findsNothing);
  });

  testWidgets('turunkan rekaman: konfirmasi menyebut akibat, lalu melaporkan jumlah', (tester) async {
    final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaProgram, {'diturunkan': 5}, aksi: Kontrak.aksiKelolaProgramTurunkanRekaman);
    await _pasang(tester, programUbah(), fungsi: fungsi);
    await ketuk(tester, _tombol('Turunkan rekaman'));
    expect(find.textContaining('tidak bisa lagi menontonnya'), findsOneWidget);
    expect(dalamDialog('Untuk satu rekaman, buka pertemuannya dari langkah Pemantauan lalu tekan Ubah rekaman dan catatan.'), findsOneWidget);
    await ketuk(tester, find.text('Batal'));
    expect(fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramTurunkanRekaman), isEmpty);
    await ketuk(tester, _tombol('Turunkan rekaman'));
    await ketuk(tester, find.widgetWithText(FilledButton, 'Turunkan rekaman').last);
    final p = fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramTurunkanRekaman).single;
    expect(p.data['programId'], idProgramContoh);
    expect(p.data.containsKey('pertemuanId'), isFalse);
    expect(fungsi.kunciPanggilan, ['${Kontrak.callableKelolaProgram}.${Kontrak.aksiKelolaProgramTurunkanRekaman}'], reason: 'hanya turunkan rekaman');
    expect(find.text('5 rekaman diturunkan.'), findsOneWidget);
  });

  testWidgets('turunkan rekaman: abstrak yang ikut terhenti disebut selama program berjalan saja (A-210)', (tester) async {
    await _pasang(tester, _terbitAsli, sekarang: _sebelumAkhir);
    expect(
      find.text(
        'Mengosongkan tautan rekaman semua pertemuan dari portal; peserta juga tidak bisa lagi mengirim abstrak untuk pertemuan itu. Tidak bisa '
        'dikembalikan otomatis.',
      ),
      findsOneWidget,
    );
    await ketuk(tester, _tombol('Turunkan rekaman'));
    expect(dalamDialog('Peserta tidak bisa lagi menontonnya dan tidak bisa lagi mengirim abstrak untuk pertemuan itu.'), findsOneWidget);

    for (final (keadaan, p, sekarang) in [('selesai', _selesaiAsli, _sebelumAkhir), ('lewat tanggal berakhir', _terbitAsli, _akhirProgram)]) {
      await _pasang(tester, p, bacaSaja: p.status == StatusProgram.selesai, sekarang: sekarang);
      expect(find.text('Mengosongkan tautan rekaman semua pertemuan dari portal. Tidak bisa dikembalikan otomatis.'), findsOneWidget, reason: keadaan);
      await ketuk(tester, _tombol('Turunkan rekaman'));
      expect(dalamDialog('Peserta tidak bisa lagi menontonnya. Tautannya tidak bisa dikembalikan otomatis.'), findsOneWidget, reason: keadaan);
      expect(find.textContaining('abstrak'), findsNothing, reason: keadaan);
    }
  });

  testWidgets('galat server pada aksi ditampilkan sebagai pesan Indonesia', (tester) async {
    final fungsi = FakeFungsiBimbel()
      ..aturGalat(Kontrak.callableKelolaProgram, const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'), aksi: Kontrak.aksiKelolaProgramTurunkanRekaman);
    await _pasang(tester, programUbah(), fungsi: fungsi);
    await ketuk(tester, _tombol('Turunkan rekaman'));
    await ketuk(tester, find.widgetWithText(FilledButton, 'Turunkan rekaman').last);
    expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
  });

  testWidgets('selama proses semua tombol dinonaktifkan dan ada indikator', (tester) async {
    final fungsi = FakeFungsiBimbel();
    final tahan = fungsi.tahan(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramTurunkanRekaman);
    await _pasang(tester, programUbah(), fungsi: fungsi);
    await ketuk(tester, _tombol('Turunkan rekaman'));
    await tester.tap(find.widgetWithText(FilledButton, 'Turunkan rekaman').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(_aktif(tester, 'Salin program'), isFalse);
    expect(_aktif(tester, 'Isi data contoh'), isFalse);
    expect(_aktif(tester, 'Hapus program'), isFalse);
    tahan.complete({'diturunkan': 0});
    await tester.pumpAndSettle();
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('Tidak ada rekaman yang perlu diturunkan.'), findsOneWidget);
    expect(_aktif(tester, 'Salin program'), isTrue);
  });

  testWidgets('hapus: program asli belum layak menampilkan alasan tanpa tombol', (tester) async {
    await _pasang(tester, _terbitAsli);
    expect(_tombol('Hapus program'), findsNothing);
    expect(find.textContaining('hanya bisa dihapus setelah selesai'), findsOneWidget);
  });

  testWidgets('hapus program uji: pratinjau, pilih tryout, ketik judul, lalu hapus dan kembali ke daftar', (tester) async {
    final fungsi = FakeFungsiBimbel()
      ..atur(Kontrak.callableKelolaProgram, {
        'hitungan': {'pendaftar': 40, 'keanggotaan': 38, 'foto': 40, 'materi': 6, 'absen': 120},
        'tryout': [
          {'ujianId': 'ujian-1', 'judul': 'Tryout Satu', 'jumlahSoal': 160},
          {'ujianId': 'ujian-2', 'judul': 'Tryout Dua', 'jumlahSoal': 80},
        ],
        'jumlahBankSoal': 3,
      }, aksi: Kontrak.aksiKelolaProgramPratinjauHapus)
      ..atur(Kontrak.callableHapusProgram, {'dihapus': true, 'dilepas': ['ujian-2'], 'anggota': []});
    await _pasang(tester, programUbah(), fungsi: fungsi);
    await ketuk(tester, _tombol('Hapus program'));
    expect(find.text('Yang ikut terhapus'), findsOneWidget);
    expect(find.text('• 40 pendaftar'), findsOneWidget);
    expect(find.text('• 120 catatan absen'), findsOneWidget);
    expect(find.textContaining('3 butir bank soal terkait'), findsOneWidget);
    expect(find.text('Tryout Satu'), findsOneWidget);
    expect(
      dalamDialog('Bila masih terbit dan belum ditutup, tryout itu kembali menjadi draf supaya tidak terbuka untuk semua akun.'),
      findsOneWidget,
    );
    await ketuk(tester, find.text('Tryout Satu'));
    await ketuk(tester, find.widgetWithText(FilledButton, 'Lanjut'));
    expect(find.textContaining('Hapus program "Bimbel UTBK Angkatan Contoh"?'), findsOneWidget);
    expect(fungsi.panggilanUntuk(Kontrak.callableHapusProgram), isEmpty);
    await tester.enterText(find.byType(TextField).last, 'Bimbel UTBK Angkatan Contoh');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Hapus program').last);
    await tester.pumpAndSettle();
    final p = fungsi.panggilanUntuk(Kontrak.callableHapusProgram).single;
    expect(p.data['programId'], idProgramContoh);
    expect(p.data['konfirmasi'], 'Bimbel UTBK Angkatan Contoh');
    expect(p.data['hapusUjianIds'], ['ujian-1']);
    // Daftar lengkap: satu pratinjau lalu satu hapus; tidak ada simpan, turunkan rekaman, atau callable lain.
    expect(fungsi.kunciPanggilan, ['${Kontrak.callableKelolaProgram}.${Kontrak.aksiKelolaProgramPratinjauHapus}', Kontrak.callableHapusProgram]);
    expect(find.text('Daftar program palsu'), findsOneWidget);
  });

  testWidgets('hapus seminar uji: yang ikut terhapus disebut dengan istilah seminar (A-200)', (tester) async {
    final fungsi = FakeFungsiBimbel()
      ..atur(Kontrak.callableKelolaProgram, {
        'hitungan': {'pendaftar': 12, 'keanggotaan': 0, 'foto': 0, 'materi': 0, 'absen': 0},
        'tryout': [],
        'jumlahBankSoal': 0,
        'sertifikat': {'jumlah': 2, 'ikutDihapus': true},
      }, aksi: Kontrak.aksiKelolaProgramPratinjauHapus);
    await _pasang(tester, seminarContoh(timpa: {'uji': true, 'absenDibuka': false}), fungsi: fungsi);
    await ketuk(tester, _tombol('Hapus program'));
    expect(find.text('Yang ikut terhapus'), findsOneWidget);
    expect(dalamDialog('• 12 pendaftar beserta catatan hadirnya'), findsOneWidget);
    expect(dalamDialog('• 2 sertifikat (program uji)'), findsOneWidget);
    for (final kata in ['keanggotaan', 'foto', 'materi', 'catatan absen']) {
      expect(find.descendant(of: find.byType(AlertDialog), matching: find.textContaining(kata)), findsNothing, reason: kata);
    }
    await ketuk(tester, find.widgetWithText(FilledButton, 'Lanjut'));
    expect(find.textContaining('termasuk pendaftar dan catatan hadirnya'), findsOneWidget);
    expect(find.textContaining('anggota, foto, materi'), findsNothing);
  });

  testWidgets('hapus seminar uji yang pendaftarnya mengunggah berkas: jumlah berkasnya disebut', (tester) async {
    final fungsi = FakeFungsiBimbel()
      ..atur(Kontrak.callableKelolaProgram, {
        'hitungan': {'pendaftar': 3, 'keanggotaan': 0, 'foto': 3, 'materi': 0, 'absen': 0},
        'tryout': [],
        'jumlahBankSoal': 0,
      }, aksi: Kontrak.aksiKelolaProgramPratinjauHapus);
    await _pasang(tester, seminarContoh(timpa: {'uji': true, 'absenDibuka': false}), fungsi: fungsi);
    await ketuk(tester, _tombol('Hapus program'));
    expect(dalamDialog('• 3 pendaftar beserta catatan hadirnya'), findsOneWidget);
    expect(dalamDialog('• 3 berkas yang diunggah pendaftar'), findsOneWidget);
  });

  testWidgets('hapus: batal di pratinjau tidak memanggil hapus; galat hapus ditampilkan', (tester) async {
    final fungsi = FakeFungsiBimbel()
      ..atur(Kontrak.callableKelolaProgram, {'hitungan': {}, 'tryout': [], 'jumlahBankSoal': 0}, aksi: Kontrak.aksiKelolaProgramPratinjauHapus)
      ..aturGalat(Kontrak.callableHapusProgram, const GalatBimbel(kode: 'failed-precondition', pesan: 'Tindakan ini belum bisa dilakukan saat ini.'));
    await _pasang(tester, programUbah(), fungsi: fungsi);
    await ketuk(tester, _tombol('Hapus program'));
    await ketuk(tester, find.text('Batal'));
    expect(fungsi.kunciPanggilan, ['${Kontrak.callableKelolaProgram}.${Kontrak.aksiKelolaProgramPratinjauHapus}'], reason: 'batal di pratinjau: hanya pratinjau yang terpanggil');
    await ketuk(tester, _tombol('Hapus program'));
    await ketuk(tester, find.widgetWithText(FilledButton, 'Lanjut'));
    await tester.enterText(find.byType(TextField).last, 'Bimbel UTBK Angkatan Contoh');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Hapus program').last);
    await tester.pumpAndSettle();
    expect(find.text('Tindakan ini belum bisa dilakukan saat ini.'), findsOneWidget);
    expect(find.text('Daftar program palsu'), findsNothing);
    expect(fungsi.kunciPanggilan, ['${Kontrak.callableKelolaProgram}.${Kontrak.aksiKelolaProgramPratinjauHapus}', '${Kontrak.callableKelolaProgram}.${Kontrak.aksiKelolaProgramPratinjauHapus}', Kontrak.callableHapusProgram], reason: 'satu percobaan hapus, tanpa pengulangan otomatis');
  });

  for (final kode in ['unavailable', 'deadline-exceeded']) {
    testWidgets('hapus: jawaban server hilang ($kode): penghapusannya mungkin tetap berjalan, bukan disuruh mencoba lagi (A-211)', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..atur(Kontrak.callableKelolaProgram, {'hitungan': {}, 'tryout': [], 'jumlahBankSoal': 0}, aksi: Kontrak.aksiKelolaProgramPratinjauHapus)
        ..aturGalat(Kontrak.callableHapusProgram, GalatBimbel(kode: kode, pesan: GalatBimbel.pesanTakTerjangkau));
      await _pasang(tester, programUbah(), fungsi: fungsi);
      await ketuk(tester, _tombol('Hapus program'));
      await ketuk(tester, find.widgetWithText(FilledButton, 'Lanjut'));
      await tester.enterText(find.byType(TextField).last, 'Bimbel UTBK Angkatan Contoh');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Hapus program').last);
      await tester.pumpAndSettle();
      expect(
        find.text('Sambungan terputus. Penghapusan mungkin tetap berjalan di server. Tunggu sebentar, lalu lihat lagi di daftar program.'),
        findsOneWidget,
      );
      expect(find.textContaining('Periksa koneksi lalu coba lagi'), findsNothing);
      expect(find.text('Daftar program palsu'), findsNothing);
      expect(_aktif(tester, 'Hapus program'), isTrue);
    });
  }

  testWidgets('selesai dengan data dibersihkan layak dihapus; program sedang dihapus bisa dilanjutkan', (tester) async {
    await _pasang(tester, programUbah(timpa: {'uji': false, 'status': 'selesai', 'dataDihapus': ts(DateTime.utc(2029, 1, 1))}), bacaSaja: true);
    expect(_tombol('Hapus program'), findsOneWidget);
    await _pasang(tester, programUbah(timpa: {'status': 'dihapus'}), bacaSaja: true);
    expect(find.text('Program sedang dihapus. Lanjutkan penghapusan di bagian bawah.'), findsOneWidget);
    expect(_tombol('Lanjutkan penghapusan'), findsOneWidget);
    expect(_tombol('Salin program'), findsNothing);
  });

  testWidgets('seminar: tanpa salin dan turunkan rekaman; kembali ke draf hanya selama belum ada pendaftar, sama dengan bimbel (A-210)', (tester) async {
    const alasan = 'Sudah ada pendaftar, jadi program tidak bisa dikembalikan ke draf.';
    await _pasang(tester, programSeminar());
    expect(_tombol('Salin program'), findsNothing);
    expect(_tombol('Turunkan rekaman'), findsNothing);
    expect(_aktif(tester, 'Kembalikan ke draf'), isFalse);
    expect(find.text(alasan), findsOneWidget);
    expect(_aktif(tester, 'Tandai selesai'), isTrue);

    final kosong = programUbah(nama: 'seminar lama dengan kuota besar', timpa: {'jumlahPendaftar': 0});
    final r = await _pasang(tester, kosong);
    expect(find.text(alasan), findsNothing);
    await ketuk(tester, _tombol('Kembalikan ke draf'));
    await ketuk(tester, find.widgetWithText(FilledButton, 'Kembalikan ke draf'));
    expect(r.panggilan.single.perubahan, {'status': 'draf'});
  });

  for (final (lebar, tinggi) in ukuranLayar) {
    for (final skala in skalaTeks) {
      testWidgets('tanpa overflow pada $lebar x $tinggi, skala teks $skala', (tester) async {
        final fungsi = FakeFungsiBimbel()
          ..atur(Kontrak.callableKelolaProgram, {
            'hitungan': {'pendaftar': 40},
            'tryout': [
              {'ujianId': 'ujian-1', 'judul': 'Tryout dengan judul yang cukup panjang untuk diuji pada layar sempit', 'jumlahSoal': 160},
            ],
            'jumlahBankSoal': 3,
          }, aksi: Kontrak.aksiKelolaProgramPratinjauHapus);
        await _pasang(tester, programUbah(), fungsi: fungsi, lebar: lebar, tinggi: tinggi, skala: skala);
        // Telusuri semua kartu aksi bertahap sampai Hapus program di paling bawah.
        final a = await telusuriSemua(tester);
        expect(a.teks, containsAll([
          'Status program',
          'Kembalikan ke draf',
          'Tandai selesai',
          'Aksi lain',
          'Salin program',
          'Isi data contoh',
          'Turunkan rekaman',
          'Hapus program beserta datanya',
        ]));
        await gulirKeAwal(tester);
        await ketuk(tester, _tombol('Hapus program'));
        expect(find.text('Yang ikut terhapus'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await ketuk(tester, find.text('Batal'));
        await _pasang(tester, _terbitAsli, lebar: lebar, tinggi: tinggi, skala: skala);
        final b = await telusuriSemua(tester);
        expect(b.teks, containsAll([
          'Status program',
          'Tandai selesai',
          'Salin program',
          'Turunkan rekaman',
          'Program yang bukan uji coba atau draf kosong hanya bisa dihapus setelah selesai dan datanya dibersihkan otomatis oleh sistem.',
        ]));
        expect(b.ada('Isi data contoh'), isFalse, reason: 'data contoh hanya untuk program uji');
      });
    }
  }

}
