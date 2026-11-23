import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/util/bimbel/jendela_meet.dart';
import 'package:portal/widget/bimbel/bersama/komponen_umum.dart' show AksesMeet, aksesMeet;

// Satu aturan jendela Meet untuk beranda peserta, jadwal, dan halaman pertemuan: aktif dari mulai - 15 menit (termasuk)
// sampai selesai (tidak termasuk). Absen yang dibuka lagi sesudah selesai tidak membuka Meet lagi (A-84 usulan).

final _mulai = DateTime.utc(2027, 3, 15, 5, 30);
final _selesai = DateTime.utc(2027, 3, 15, 7);
const _meet = Meet(id: 'A_pu_1', tautan: 'https://meet.google.com/abc-defg-hij');

Pertemuan _p({DateTime? mulai, DateTime? selesai, bool absenTerbuka = false}) => Pertemuan(
  id: 'A_pu_1',
  kelas: 'A',
  mapel: 'pu',
  fase: 1,
  mulai: mulai,
  selesai: selesai,
  absenDibuka: absenTerbuka,
  // Absen dibuka lagi sampai 3 jam sesudah selesai (jendela buka fasilitator: selesai + 180 menit).
  absenSampai: absenTerbuka ? _selesai.add(const Duration(hours: 3)) : null,
);

/// Satu baris tabel: waktu dinyatakan sebagai selisih dari titik acuan, dan posisi jendela yang diharapkan.
typedef _Baris = ({String nama, DateTime waktu, JendelaMeet harapan, AksesMeet akses});

void main() {
  final tabel = <_Baris>[
    (nama: 'mulai - 15 menit - 1 ms', waktu: _mulai.subtract(const Duration(minutes: 15, milliseconds: 1)), harapan: JendelaMeet.belumDibuka, akses: AksesMeet.belumDibuka),
    (nama: 'mulai - 15 menit', waktu: _mulai.subtract(const Duration(minutes: 15)), harapan: JendelaMeet.terbuka, akses: AksesMeet.aktif),
    (nama: 'mulai', waktu: _mulai, harapan: JendelaMeet.terbuka, akses: AksesMeet.aktif),
    (nama: 'selesai - 1 ms', waktu: _selesai.subtract(const Duration(milliseconds: 1)), harapan: JendelaMeet.terbuka, akses: AksesMeet.aktif),
    (nama: 'selesai', waktu: _selesai, harapan: JendelaMeet.selesai, akses: AksesMeet.selesai),
    (nama: 'selesai + 30 menit', waktu: _selesai.add(const Duration(minutes: 30)), harapan: JendelaMeet.selesai, akses: AksesMeet.selesai),
  ];

  // Tiap baris diperiksa dua kali: absen tertutup dan absen terbuka (dibuka lagi). Hasilnya harus sama.
  for (final absenTerbuka in [false, true]) {
    group('jendela Meet, absen ${absenTerbuka ? 'terbuka' : 'tertutup'}', () {
      final p = _p(mulai: _mulai, selesai: _selesai, absenTerbuka: absenTerbuka);

      for (final b in tabel) {
        test(b.nama, () {
          expect(jendelaMeet(p, b.waktu), b.harapan);
          expect(meetAktif(p, b.waktu), b.harapan == JendelaMeet.terbuka);
          expect(aksesMeet(p, _meet, b.waktu), b.akses);
        });
      }
    });
  }

  test('absen dibuka lagi pada selesai + 30 menit memang terbuka, tetapi tidak membuka Meet', () {
    final p = _p(mulai: _mulai, selesai: _selesai, absenTerbuka: true);
    final waktu = _selesai.add(const Duration(minutes: 30));
    expect(p.absenTerbuka(waktu), isTrue, reason: 'syarat tes: absen memang terbuka');
    expect(p.status(waktu), StatusPertemuan.absenTerbuka);
    expect(meetAktif(p, waktu), isFalse);
    expect(aksesMeet(p, _meet, waktu), AksesMeet.selesai);
  });

  test('tanpa jadwal lengkap jendelanya tidak bisa dihitung', () {
    expect(jendelaMeet(_p(), _mulai), JendelaMeet.tanpaJadwal);
    expect(jendelaMeet(_p(mulai: _mulai), _mulai), JendelaMeet.tanpaJadwal);
    expect(jendelaMeet(_p(selesai: _selesai), _mulai), JendelaMeet.tanpaJadwal);
    expect(meetAktif(_p(mulai: _mulai), _mulai), isFalse);
    expect(awalMeet(_p()), isNull);
    expect(aksesMeet(_p(), _meet, _mulai), AksesMeet.tidakDijadwalkan);
  });

  test('awalMeet = mulai - 15 menit', () {
    expect(awalMeet(_p(mulai: _mulai, selesai: _selesai)), _mulai.subtract(const Duration(minutes: 15)));
    expect(jendelaMeetSebelum, const Duration(minutes: 15));
  });

  test('tautan kosong tetap didahulukan atas jendela (keterangan "Tautan Meet belum diisi")', () {
    final p = _p(mulai: _mulai, selesai: _selesai);
    expect(aksesMeet(p, null, _mulai), AksesMeet.tautanKosong);
    expect(aksesMeet(p, const Meet(id: 'A_pu_1'), _selesai.add(const Duration(minutes: 30))), AksesMeet.tautanKosong);
  });
}
