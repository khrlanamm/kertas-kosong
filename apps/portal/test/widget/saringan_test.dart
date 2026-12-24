import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/widget/bilah_aksi.dart';
import 'package:portal/widget/saringan.dart';
import 'package:portal/widget/tab_bagian.dart';

import '../bimbel/bantu/bantu_telusur.dart';

Widget _bungkus(Widget anak) => MaterialApp(home: Scaffold(body: anak));

void main() {
  testWidgets('ChipSaring menampilkan hitungan dan melaporkan pilihan', (tester) async {
    String? dipilih;
    await tester.pumpWidget(
      _bungkus(
        ChipSaring<String>(
          awalanKunci: 'uji',
          pilihan: const [PilihanSaring('semua', 'Semua', jumlah: 3), PilihanSaring('draf', 'Draf', jumlah: 1), PilihanSaring('x', 'Tanpa angka')],
          terpilih: 'semua',
          padaPilih: (v) => dipilih = v,
        ),
      ),
    );
    expect(find.text('Semua (3)'), findsOneWidget);
    expect(find.text('Tanpa angka'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('uji-draf')));
    expect(dipilih, 'draf');
  });

  testWidgets('KolomCari: tombol hapus muncul saat berisi dan mengosongkan kolom', (tester) async {
    final c = TextEditingController();
    var ubah = 0;
    await tester.pumpWidget(_bungkus(KolomCari(controller: c, label: 'Cari', padaUbah: () => ubah++)));
    expect(find.byTooltip('Hapus pencarian'), findsNothing);
    await tester.enterText(find.byType(TextField), 'abc');
    await tester.pump();
    expect(ubah, 1);
    await tester.tap(find.byTooltip('Hapus pencarian'));
    await tester.pump();
    expect(c.text, isEmpty);
    expect(ubah, 2);
    expect(find.byTooltip('Hapus pencarian'), findsNothing);
  });

  testWidgets('KolomCari terbaca dengan namanya saja, dan kotaknya tidak menutupi filter di bawahnya', (tester) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final semantik = tester.ensureSemantics();
    await tester.pumpWidget(
      _bungkus(
        Card(
          child: Column(
            children: [
              KolomCari(controller: TextEditingController(), label: 'Cari judul tryout', padaUbah: () {}),
              ChipSaring<String>(pilihan: const [PilihanSaring('semua', 'Semua'), PilihanSaring('draf', 'Draf')], terpilih: 'semua', padaPilih: (_) {}),
              const RingkasanSaring(tampil: 62, total: 62, satuan: 'tryout'),
            ],
          ),
        ),
      ),
    );
    expect(namaKolomTerbaca(tester, find.byType(TextField)), 'Cari judul tryout');
    final ringkasan = find.semantics.byLabel('Menampilkan 62 dari 62 tryout.').evaluate().single;
    expect(kotakSimpul(ringkasan), tester.getRect(find.byType(RingkasanSaring)));
    semantik.dispose();
  });

  testWidgets('RingkasanSaring dan KosongSaring', (tester) async {
    var reset = false;
    await tester.pumpWidget(
      _bungkus(
        ListView(
          children: [
            const RingkasanSaring(tampil: 2, total: 5, satuan: 'program'),
            KosongSaring(padaReset: () => reset = true),
          ],
        ),
      ),
    );
    expect(find.text('Menampilkan 2 dari 5 program.'), findsOneWidget);
    expect(find.text('Tidak ada yang cocok'), findsOneWidget);
    await tester.tap(find.text('Tampilkan semua'));
    expect(reset, isTrue);
  });

  testWidgets('BilahAksi menata keterangan dan aksi tanpa luapan di 320 dp', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _bungkus(
        Column(
          children: [
            const Expanded(child: SizedBox()),
            BilahAksi(
              sibuk: true,
              keterangan: const Text('Belum disimpan'),
              aksi: [OutlinedButton(onPressed: () {}, child: const Text('Buang perubahan')), FilledButton(onPressed: () {}, child: const Text('Simpan'))],
            ),
          ],
        ),
      ),
    );
    expect(find.text('Belum disimpan'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('TabBagian: ketuk memanggil padaPilih, perubahan dari luar tidak', (tester) async {
    final dipilih = <int>[];
    var terpilih = 0;
    late StateSetter atur;
    await tester.pumpWidget(
      _bungkus(
        StatefulBuilder(
          builder: (context, setState) {
            atur = setState;
            return TabBagian(
              awalanKunci: 'peran',
              terpilih: terpilih,
              padaPilih: (i) {
                dipilih.add(i);
                setState(() => terpilih = i);
              },
              tab: const [
                ItemTabBagian(id: 'peserta', label: 'Peserta'),
                ItemTabBagian(id: 'tentor', label: 'Tentor', lencana: Icon(Icons.warning_amber_rounded, size: 16)),
                ItemTabBagian(id: 'fasilitator', label: 'Fasilitator'),
              ],
            );
          },
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('tab-peran-tentor')));
    await tester.pumpAndSettle();
    expect(dipilih, [1]);
    atur(() => terpilih = 2);
    await tester.pumpAndSettle();
    expect(dipilih, [1]);
    expect(tester.widget<TabBar>(find.byType(TabBar)).controller!.index, 2);
  });
}
