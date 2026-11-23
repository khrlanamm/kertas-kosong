import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/halaman/bimbel/privasi/data_saya_provider.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../rute/bantu_rute.dart';
import 'bantu_privasi.dart';

// Provider data per program di Data saya tidak boleh hidup selamanya: tiap kali layar dibuka, datanya (termasuk daftar
// skor untuk peringkat) dibaca baru, dan listener Firestore-nya dilepas saat layar ditutup. Peringkat juga bisa disegarkan
// dari layar tanpa menunggu galat.

Finder _tombol(String teks) => find.ancestor(of: find.text(teks), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('umur provider', () {
    test('semua provider per program dilepas begitu Data saya ditutup', () async {
      final repo = FakeRepoBimbel();
      addTearDown(repo.tutup);
      isiLengkap(repo);
      final container = ProviderContainer(
        overrides: [
          ...overrideBimbel(repo: repo, fungsi: FakeFungsiBimbel(), uid: uidSaya, sekarang: waktuAktif),
          penggunaPalsu(penggunaContoh()),
          sesiPalsu(const []),
          ujianPalsu(const []),
          pendaftaranLamaPalsu(const []),
        ],
      );
      addTearDown(container.dispose);
      final kunci = (pid: idProgramContoh, uid: uidSaya);

      final langganan = container.listen(dataSayaProvider, (_, _) {});
      await pumpEventQueue();
      expect(container.read(dataSayaProvider).skor.value, isNotNull, reason: 'data termuat');
      expect(container.exists(pendaftarProgramSayaProvider(kunci)), isTrue);
      expect(container.exists(skorProgramSayaProvider(kunci)), isTrue);
      expect(container.exists(absenProgramSayaProvider(kunci)), isTrue);
      expect(container.exists(koreksiProgramSayaProvider(kunci)), isTrue);
      expect(container.exists(abstrakProgramSayaProvider(kunci)), isTrue);
      expect(container.exists(peringkatProgramProvider(idProgramContoh)), isTrue);

      langganan.close();
      await pumpEventQueue();
      expect(container.exists(dataSayaProvider), isFalse);
      expect(container.exists(pendaftarProgramSayaProvider(kunci)), isFalse);
      expect(container.exists(skorProgramSayaProvider(kunci)), isFalse);
      expect(container.exists(absenProgramSayaProvider(kunci)), isFalse);
      expect(container.exists(koreksiProgramSayaProvider(kunci)), isFalse);
      expect(container.exists(abstrakProgramSayaProvider(kunci)), isFalse);
      expect(container.exists(peringkatProgramProvider(idProgramContoh)), isFalse);
    });

    test('membuka Data saya lagi membaca daftar skor baru, bukan yang tersimpan dari kunjungan lalu', () async {
      final repo = FakeRepoBimbel();
      addTearDown(repo.tutup);
      isiLengkap(repo);
      final container = ProviderContainer(
        overrides: [
          ...overrideBimbel(repo: repo, fungsi: FakeFungsiBimbel(), uid: uidSaya, sekarang: waktuAktif),
          penggunaPalsu(penggunaContoh()),
          sesiPalsu(const []),
          ujianPalsu(const []),
          pendaftaranLamaPalsu(const []),
        ],
      );
      addTearDown(container.dispose);

      var langganan = container.listen(dataSayaProvider, (_, _) {});
      await pumpEventQueue();
      expect(container.read(dataSayaProvider).posisi?.peringkat, 2);
      langganan.close();
      await pumpEventQueue();

      // Saat layar tertutup, poin saya naik di server.
      repo.isiPeringkat(idProgramContoh, [
        const Skor(uid: uidSaya, nama: 'Rani C.', kelas: 'A', poin: 99, hadir: 3),
        const Skor(uid: 'uid-lain-1', nama: 'Budi S.', kelas: 'A', poin: 50, hadir: 3),
        const Skor(uid: 'uid-lain-2', nama: 'Cici D.', kelas: 'B', poin: 10, hadir: 1),
      ]);
      langganan = container.listen(dataSayaProvider, (_, _) {});
      await pumpEventQueue();
      expect(container.read(dataSayaProvider).posisi?.peringkat, 1);
      langganan.close();
    });
  });

  group('segarkan peringkat', () {
    testWidgets('Perbarui peringkat membaca ulang daftar skor dan posisi berubah', (tester) async {
      FakeRepoBimbel? repo;
      await pasangDataSaya(
        tester,
        isi: (r) {
          isiLengkap(r);
          repo = r;
        },
      );
      expect(find.text('2 dari 3'), findsOneWidget);

      repo!.isiPeringkat(idProgramContoh, [
        const Skor(uid: uidSaya, nama: 'Rani C.', kelas: 'A', poin: 99, hadir: 3),
        const Skor(uid: 'uid-lain-1', nama: 'Budi S.', kelas: 'A', poin: 50, hadir: 3),
        const Skor(uid: 'uid-lain-2', nama: 'Cici D.', kelas: 'B', poin: 10, hadir: 1),
      ]);
      await tester.pumpAndSettle();
      // Daftar skor dibaca sekali untuk layar ini: belum berubah sebelum disegarkan.
      expect(find.text('2 dari 3'), findsOneWidget);

      final tombol = _tombol('Perbarui peringkat');
      await tester.ensureVisible(tombol);
      await tester.pump();
      await tester.tap(tombol);
      await tester.pumpAndSettle();
      expect(find.text('1 dari 3'), findsOneWidget);
      expect(find.text('2 dari 3'), findsNothing);
    });

    testWidgets('tombol hanya ada untuk peserta yang punya poin, dan sasaran sentuhnya 48 dp', (tester) async {
      await pasangDataSaya(tester, isi: isiLengkap);
      final tombol = _tombol('Perbarui peringkat');
      await tester.ensureVisible(tombol);
      await tester.pump();
      expect(tester.getSize(tombol).height, greaterThanOrEqualTo(48));

      await pasangDataSaya(tester, isi: (repo) => isiKosong(repo));
      expect(find.text('Perbarui peringkat'), findsNothing);
    });
  });
}
