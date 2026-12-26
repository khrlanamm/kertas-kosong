import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:portal/app.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/rute.dart';

/// Pasang [PortalApp] yang sebenarnya, tanpa akun dan dengan [rute] pengganti, untuk menguji yang dipasang di atas semua halaman
/// (`MaterialApp.router(builder:)`). Yang dibuka [lokasi], atau rute pertama.
Future<GoRouter> pasangPortal(WidgetTester tester, List<GoRoute> rute, {String? lokasi}) async {
  final router = GoRouter(initialLocation: lokasi ?? rute.first.path, routes: rute);
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ruteProvider.overrideWithValue(router),
        authProvider.overrideWith((ref) => Stream.value(null)),
      ],
      child: const PortalApp(),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}
