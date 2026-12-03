import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/tema.dart';
import 'package:portal/widget/bimbel/bersama/komponen_umum.dart';
import 'package:portal/widget/kartu_bagian.dart';
import 'package:portal/widget/kepala_halaman.dart';
import 'package:portal/widget/latar.dart';
import 'package:portal/widget/spanduk.dart';
import 'package:portal/widget/umum.dart';

/// Widget bersama di bawah tema asli (`buatTema`): tidak meluap di ponsel sempit dengan teks dua kali lipat, dan semua tombol
/// punya sasaran sentuh minimal 48 dp.
void main() {
  Widget contoh() => SingleChildScrollView(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const KepalaHalaman(
          eyebrow: 'BAGIAN 1 DARI 8',
          judul: 'Halo, Sekar!',
          keterangan: 'Kelas A · Bimbel Ayo Kuliah 2027',
        ),
        KartuBagian(
          judul: 'Pertemuan berikutnya',
          ikon: Icons.event_outlined,
          keterangan: 'Penalaran Umum, Fase 1',
          penekanan: true,
          aksi: const Label('Terjadwal', nada: Nada.info),
          tautan: TextButton(
            onPressed: () {},
            child: const Text('Lihat jadwal'),
          ),
          jarakBawah: 16,
          child: const TeksStabilo(
            'Penalaran Umum dan Pengetahuan Kuantitatif',
          ),
        ),
        for (final n in Nada.values) ...[
          Spanduk(
            nada: n,
            judul: 'Judul ${n.name}',
            pesan:
                'Pesan untuk nada ${n.name} yang cukup panjang supaya terbungkus ke beberapa baris.',
            aksi: OutlinedButton(onPressed: () {}, child: const Text('Aksi')),
          ),
          const SizedBox(height: 8),
        ],
        const JudulBagian(
          'Jadwal terdekat',
          ikon: Icons.calendar_month_outlined,
          keterangan: 'Tujuh hari ke depan',
        ),
        GalatSebaris('Daftar slot belum bisa dimuat.', ulangi: () {}),
        const SizedBox(height: 120, child: Memuat(pesan: 'Memuat jadwal')),
        PesanGalat('Data gagal dimuat.', ulangi: () {}),
        Kosong(
          ikon: Icons.inbox_outlined,
          judul: 'Belum ada rekaman',
          pesan: 'Rekaman muncul di sini setelah kelas selesai.',
          aksi: FilledButton(
            onPressed: () {},
            child: const Text('Lihat jadwal'),
          ),
        ),
        const SizedBox(
          height: 80,
          child: LatarGarisBuku(child: SizedBox.expand()),
        ),
      ],
    ),
  );

  Future<void> pasang(WidgetTester tester, {double skala = 1}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buatTema(),
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: skala,
          maxScaleFactor: skala,
          child: Scaffold(body: contoh()),
        ),
      ),
    );
    await tester.pump();
  }

  for (final skala in [1.0, 2.0]) {
    testWidgets(
      'widget bersama tidak meluap di 390 dp dengan skala teks $skala',
      (tester) async {
        await pasang(tester, skala: skala);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('tombol di bawah tema punya sasaran sentuh minimal 48 dp', (
    tester,
  ) async {
    await pasang(tester);
    final tombol = find.byWidgetPredicate(
      (w) => w is ButtonStyleButton,
      skipOffstage: false,
    );
    expect(tombol, findsWidgets);
    for (final e in tombol.evaluate()) {
      final ukuran = (e.renderObject! as RenderBox).size;
      expect(
        ukuran.height,
        greaterThanOrEqualTo(48),
        reason: '${e.widget} tingginya ${ukuran.height}',
      );
      expect(
        ukuran.width,
        greaterThanOrEqualTo(48),
        reason: '${e.widget} lebarnya ${ukuran.width}',
      );
    }
  });

  test('teks tiap nada berkontras minimal 4,5:1 di atas latarnya', () {
    double luminans(Color c) => c.computeLuminance();
    double kontras(Color a, Color b) {
      final la = luminans(a), lb = luminans(b);
      final terang = la > lb ? la : lb, gelap = la > lb ? lb : la;
      return (terang + 0.05) / (gelap + 0.05);
    }

    for (final n in Nada.values) {
      expect(
        kontras(n.teks, n.latar),
        greaterThanOrEqualTo(4.5),
        reason: n.name,
      );
      expect(
        kontras(n.ikon, n.latar),
        greaterThanOrEqualTo(3),
        reason: '${n.name} ikon',
      );
    }
    expect(kontras(Warna.teksRedup, Warna.kertas), greaterThanOrEqualTo(4.5));
    expect(kontras(Warna.garisTegas, Colors.white), greaterThanOrEqualTo(2.9));
  });
}
