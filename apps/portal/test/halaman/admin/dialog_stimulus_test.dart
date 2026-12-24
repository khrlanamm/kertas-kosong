import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/admin/dialog_stimulus.dart';
import 'package:material_ui/material_ui.dart';

import 'bantu_tryout.dart';

Future<void> _buka(WidgetTester tester) async {
  final repo = RepoTryoutPalsu(const []);
  addTearDown(repo.tutup);
  tester.view
    ..physicalSize = const Size(390, 844)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [repoProvider.overrideWithValue(repo)],
      child: MaterialApp(
        home: Consumer(
          builder: (context, ref, _) => Scaffold(
            body: TextButton(onPressed: () => bukaDialogStimulus(context, ref, ujianId: 'u1', subtesId: 'pk'), child: const Text('Buka')),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Buka'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('simpan kosong: galat tampil di dalam dialog, bukan snackbar di belakangnya', (tester) async {
    await _buka(tester);
    expect(find.text('Judul bacaan'), findsOneWidget);
    expect(find.text('Terlihat oleh peserta.'), findsOneWidget);
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Judul bacaan wajib diisi.'), findsOneWidget);
    expect(find.text('Isi bacaan wajib diisi.'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'Teks 1');
    await tester.pumpAndSettle();
    expect(find.text('Judul bacaan wajib diisi.'), findsNothing);
  });

  testWidgets('batal: bertanya hanya bila ada ketikan', (tester) async {
    await _buka(tester);
    await tester.enterText(find.byType(TextField).first, 'Teks 1');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(find.text('Buang perubahan?'), findsOneWidget);
    await tester.tap(find.text('Batal').last);
    await tester.pumpAndSettle();
    expect(find.text('Teks 1'), findsOneWidget, reason: 'ketikan masih ada');
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Buang'));
    await tester.pumpAndSettle();
    expect(find.text('Tambah bacaan'), findsNothing);

    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(find.text('Buang perubahan?'), findsNothing);
    expect(find.text('Tambah bacaan'), findsNothing);
  });
}
