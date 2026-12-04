import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_program.dart' show PlatformSosmed;
import 'package:portal/halaman/bimbel/admin/langkah_pendaftar.dart';
import 'package:portal/halaman/bimbel/admin/pendaftar/panel_detail.dart';

import '../admin/pendaftar/bantu_seleksi.dart';
import '../bantu/fake_repo_bimbel.dart';

// Detail pendaftar: tab Foto formal / Instagram / YouTube (A-125, A-126).

const _widget = LangkahPendaftar(programId: pid);

/// Peserta dengan bukti untuk [platform] (selain itu sama dengan `buatPeserta`).
PendaftarProgram _denganBukti(String uid, List<String> platform) {
  final dasar = buatPeserta(uid);
  return PendaftarProgram(
    uid: dasar.uid,
    programId: dasar.programId,
    email: dasar.email,
    jenis: dasar.jenis,
    peran: dasar.peran,
    status: dasar.status,
    data: dasar.data,
    fotoPath: dasar.fotoPath,
    buktiPath: {for (final p in PlatformSosmed.values) if (platform.contains(p.nilai)) p: 'foto/$pid/$uid/bukti-${p.nilai}'},
    dibuat: dasar.dibuat,
  );
}

void Function(FakeRepoBimbel) _isi(List<PendaftarProgram> daftar) => (repo) {
  repo.isiProgram(pid, programBimbel());
  repo.isiPendaftarProgram(pid, daftar);
  for (final p in daftar) {
    repo.isiCatatanInternal(pid, p.uid, null);
  }
};

Future<void> _buka(WidgetTester tester, String uid) async {
  await ketukDi(tester, find.byKey(ValueKey('baris-$uid')));
  expect(find.byType(PanelDetailPendaftar), findsOneWidget);
}

Finder _tab(String label) => find.descendant(of: find.byKey(const ValueKey('tab-berkas-pendaftar')), matching: find.text(label));

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  testWidgets('tiga tab; bukti dimuat per jenis lewat ambilFoto dan tetap ada saat berpindah tab', (tester) async {
    final p = await pasang(tester, _widget, siapkan: _isi([_denganBukti('p1', ['instagram'])]), tinggi: 1400);
    await _buka(tester, 'p1');
    expect(_tab('Foto formal'), findsOneWidget);
    expect(_tab('Instagram'), findsOneWidget);
    expect(_tab('YouTube'), findsOneWidget);
    expect(find.text('Tampilkan foto'), findsOneWidget);

    await ketukDi(tester, _tab('Instagram'));
    expect(find.text('Tampilkan foto'), findsNothing);
    p.fungsi.atur(Kontrak.callableAmbilFoto, {'tipe': 'image/png', 'base64': pngKecilBase64});
    await ketukDi(tester, find.text('Tampilkan bukti Instagram'));
    expect(p.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto).single.data, {'programId': pid, 'uid': 'p1', 'jenis': 'instagram'});
    expect(find.bySemanticsLabel('Bukti Instagram Siti Aminah'), findsOneWidget);

    await ketukDi(tester, _tab('YouTube'));
    expect(find.text('Pendaftar ini tidak mengunggah bukti YouTube.'), findsOneWidget);
    expect(find.text('Tampilkan bukti YouTube'), findsNothing);

    await ketukDi(tester, _tab('Instagram'));
    expect(find.bySemanticsLabel('Bukti Instagram Siti Aminah'), findsOneWidget);
    expect(p.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto), hasLength(1), reason: 'tidak dimuat ulang');

    await ketukDi(tester, _tab('Foto formal'));
    await ketukDi(tester, find.text('Tampilkan foto'));
    expect(p.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto).last.data, {'programId': pid, 'uid': 'p1'});
  });

  testWidgets('pendaftar lama tanpa buktiPath: kedua tab bukti menyatakan tidak ada', (tester) async {
    await pasang(tester, _widget, siapkan: _isi([buatPeserta('p1')]), tinggi: 1400);
    await _buka(tester, 'p1');
    await ketukDi(tester, _tab('Instagram'));
    expect(find.text('Pendaftar ini tidak mengunggah bukti Instagram.'), findsOneWidget);
  });
}
