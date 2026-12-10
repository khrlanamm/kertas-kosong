import 'package:flutter_test/flutter_test.dart';
import 'package:portal/util/bimbel/potong_persegi.dart';

// Hitungan murni potongan persegi (dialog "Potong foto" dan pemotong di kanvas).

Matcher _dekat(Potongan p) => predicate<Potongan>(
  (x) => (x.x - p.x).abs() < 1e-9 && (x.y - p.y).abs() < 1e-9 && (x.sisi - p.sisi).abs() < 1e-9,
  'potongan $p',
);

void main() {
  group('persegiAwal', () {
    test('lanskap: persegi setinggi gambar di tengah', () {
      expect(persegiAwal(4000, 3000), _dekat((x: 0.125, y: 0, sisi: 1)));
    });

    test('potret: persegi selebar gambar, condong ke atas seperempat sisa tinggi', () {
      // Sisa tinggi 1000 piksel; 250 di atas, 750 di bawah.
      expect(persegiAwal(3000, 4000), _dekat((x: 0, y: 250 / 4000, sisi: 1)));
    });

    test('persegi: seluruh gambar', () {
      expect(persegiAwal(1080, 1080), _dekat((x: 0, y: 0, sisi: 1)));
    });

    test('ukuran tidak positif ditolak', () {
      expect(() => persegiAwal(0, 10), throwsArgumentError);
      expect(() => persegiAwal(10, -1), throwsArgumentError);
    });
  });

  group('jepitPotongan', () {
    test('persegi tidak keluar gambar dan sisi antara 1/perbesaran dan 1', () {
      expect(jepitPotongan((x: -0.5, y: 2, sisi: 3), 4000, 3000), _dekat((x: 0, y: 0, sisi: 1)));
      expect(jepitPotongan((x: 0.9, y: 0.9, sisi: 0.5), 4000, 3000), _dekat((x: 1 - 1500 / 4000, y: 0.5, sisi: 0.5)));
      expect(jepitPotongan((x: 0, y: 0, sisi: 0.01), 4000, 3000, perbesaran: 4).sisi, 0.25);
    });

    test('nilai tak hingga atau NaN menjadi nilai aman', () {
      expect(jepitPotongan((x: double.nan, y: double.infinity, sisi: double.nan), 4000, 3000), _dekat((x: 0, y: 0, sisi: 1)));
    });
  });

  group('geserPotongan', () {
    test('seret ke kanan selebar kotak: potongan bergeser ke kiri sebesar sisinya', () {
      final awal = (x: 0.25, y: 0.0, sisi: 0.5);
      // Sisi potongan 1500 piksel dari lebar 4000.
      expect(geserPotongan(awal, 0.1, 0, 4000, 3000), _dekat((x: 0.25 - 0.1 * 1500 / 4000, y: 0, sisi: 0.5)));
    });

    test('tidak bisa digeser keluar gambar', () {
      expect(geserPotongan(persegiAwal(4000, 3000), 5, 5, 4000, 3000), _dekat((x: 0, y: 0, sisi: 1)));
      expect(geserPotongan(persegiAwal(4000, 3000), -5, -5, 4000, 3000), _dekat((x: 0.25, y: 0, sisi: 1)));
    });
  });

  group('ubahSisiPotongan', () {
    test('fokus di tengah: tengah potongan tetap', () {
      final awal = persegiAwal(4000, 3000);
      final p = ubahSisiPotongan(awal, 0.5, 4000, 3000);
      // Tengah awal (2000, 1500); persegi 1500 berpusat di sana.
      expect(p, _dekat((x: (2000 - 750) / 4000, y: (1500 - 750) / 3000, sisi: 0.5)));
    });

    test('fokus di pojok kiri atas: pojok itu tetap', () {
      final p = ubahSisiPotongan((x: 0.25, y: 0.0, sisi: 1), 0.5, 4000, 3000, fx: 0, fy: 0);
      expect(p, _dekat((x: 0.25, y: 0, sisi: 0.5)));
    });

    test('sisi dijepit oleh batas perbesaran, dan diperkecil kembali tetap di dalam gambar', () {
      expect(ubahSisiPotongan(persegiAwal(4000, 3000), 0.01, 4000, 3000, perbesaran: 2).sisi, 0.5);
      final kecil = (x: 0.6, y: 0.5, sisi: 0.5);
      expect(ubahSisiPotongan(kecil, 1, 4000, 3000), _dekat((x: 0.25, y: 0, sisi: 1)));
    });
  });

  group('potonganPiksel', () {
    test('pecahan menjadi piksel; cocok untuk pratinjau dan berkas asli berasio sama', () {
      final p = (x: 0.25, y: 0.1, sisi: 0.5);
      expect(potonganPiksel(p, 4000, 3000), (x: 1000, y: 300, sisi: 1500));
      expect(potonganPiksel(p, 1600, 1200), (x: 400, y: 120, sisi: 600));
    });

    test('pembulatan tidak pernah keluar gambar', () {
      expect(potonganPiksel((x: 0.9999, y: 0.9999, sisi: 1), 401, 300), (x: 101, y: 0, sisi: 300));
      expect(potonganPiksel((x: 0, y: 0, sisi: 0), 10, 10).sisi, 1);
    });
  });

  group('sisi hasil dan batas perbesaran', () {
    test('sisiHasilPersegi: paling besar 1080, tidak pernah diperbesar', () {
      expect(sisiHasilPersegi(3024), 1080);
      expect(sisiHasilPersegi(1080), 1080);
      expect(sisiHasilPersegi(700), 700);
      expect(sisiHasilPersegi(0), 1);
    });

    test('perbesaranMaksUntuk: sisi potongan minimal 320 piksel, paling besar 4 kali', () {
      expect(perbesaranMaksUntuk(3024), perbesaranMaks);
      expect(perbesaranMaksUntuk(640), 2);
      expect(perbesaranMaksUntuk(320), 1);
      expect(perbesaranMaksUntuk(200), 1);
      expect(perbesaranMaksUntuk(null), 1);
    });
  });
}
