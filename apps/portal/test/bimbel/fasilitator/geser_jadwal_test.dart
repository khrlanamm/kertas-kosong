import 'dart:async';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/halaman/bimbel/admin/jadwal/pemilih_waktu.dart';
import 'package:portal/halaman/bimbel/admin/widget_program.dart' show hurufJudulTanggalMaks;
import 'package:portal/halaman/bimbel/fasilitator/dialog_geser_jadwal.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/tema.dart';
import 'package:portal/util/waktu.dart';
import 'package:portal/widget/bimbel/bersama/baris_jadwal.dart' show TandaJadwalDigeser;

import '../bantu/fixture_bimbel.dart';
import 'bantu_fasilitator.dart';

// Geser jadwal oleh fasilitator (kontrak 8.6, A-122): tombol di kartu beranda, dialog, pemeriksaan lokal yang mencerminkan
// server, hasil dengan peringatan, dan tanda "Jadwal digeser" di kartu.

/// Waktu WIB pada tanggal Maret 2027 (fase 1 contoh: 1 sampai 14 Maret).
DateTime wib(int hari, int jam, [int menit = 0]) => dariWib(DateTime.utc(2027, 3, hari), TimeOfDay(hour: jam, minute: menit));

/// Pemilih palsu: tanggal dan jam dijawab antrean.
PemilihWaktu pemilihPalsu({List<DateTime?> tanggal = const [], List<TimeOfDay?> jam = const []}) {
  final t = [...tanggal];
  final j = [...jam];
  return PemilihWaktu(
    pilihTanggal: (context, {required pertama, required terakhir, required awal, bantuan}) async {
      expect(bantuan!.length, lessThanOrEqualTo(hurufJudulTanggalMaks), reason: bantuan);
      return t.isEmpty ? null : t.removeAt(0);
    },
    pilihJam: (context, {required awal, bantuan}) async => j.isEmpty ? null : j.removeAt(0),
  );
}

List<Override> pemilih({List<DateTime?> tanggal = const [], List<TimeOfDay?> jam = const []}) => [
  pemilihWaktuProvider.overrideWithValue(pemilihPalsu(tanggal: tanggal, jam: jam)),
];

/// Riwayat satu geser dari 28 Februari ke jadwal contoh (1 Maret 08.00-10.00 WIB).
GeserJadwal geserContoh({String alasan = 'Bentrok dengan ujian sekolah.', DateTime? mulaiBaru}) => GeserJadwal(
  mulaiLama: DateTime.utc(2027, 2, 28, 1),
  selesaiLama: DateTime.utc(2027, 2, 28, 3),
  mulaiBaru: mulaiBaru ?? mulaiUji,
  selesaiBaru: selesaiUji,
  alasan: alasan,
  olehPeran: Kontrak.olehPeranFasilitator,
  pada: DateTime.utc(2027, 2, 20),
);

Pertemuan denganRiwayat(Pertemuan p, List<GeserJadwal> riwayat) => Pertemuan(
  id: p.id,
  kelas: p.kelas,
  mapel: p.mapel,
  fase: p.fase,
  judul: p.judul,
  mulai: p.mulai,
  selesai: p.selesai,
  absenDibuka: p.absenDibuka,
  absenSampai: p.absenSampai,
  bukaKe: p.bukaKe,
  riwayatJadwal: riwayat,
);

LingkunganUji dasar({List<Pertemuan>? pertemuan}) {
  final env = LingkunganUji();
  env.isiDasar(pertemuan: pertemuan ?? [buatPertemuan(), buatPertemuan(kelas: 'B')]);
  for (final id in ['A_pu_1', 'B_pu_1']) {
    env.isiPertemuanSaya(id);
  }
  return env;
}

/// Nilai yang tampil di tombol isian [label].
Finder isian(String label, String nilai) => find.descendant(of: find.widgetWithText(OutlinedButton, label), matching: find.text(nilai));

Finder tombolGeser(String id) => find.byKey(ValueKey('geser-$id'));
Finder get tombolSimpan => find.byKey(const Key('geser-simpan'));
bool aktif(WidgetTester tester, Finder f) => tester.widget<FilledButton>(f).onPressed != null;

Map<String, Object?> jawaban({required DateTime mulai, required DateTime selesai, List<Map<String, Object?>> peringatan = const [], bool sudahAdaAbsen = false}) => {
  'mulaiMs': mulai.millisecondsSinceEpoch,
  'selesaiMs': selesai.millisecondsSinceEpoch,
  'peringatan': peringatan,
  'sudahAdaAbsen': sudahAdaAbsen,
};

void main() {
  setUpAll(siapkanLokal);

  group('tombol Geser jadwal', () {
    testWidgets('tampil di kartu yang masih boleh digeser', (tester) async {
      final env = dasar();
      await env.pasang(tester, lokasi: '/beranda');
      expect(tombolGeser('A_pu_1'), findsOneWidget);
      expect(tombolGeser('B_pu_1'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Geser jadwal'), findsNWidgets(2));
    });

    testWidgets('tidak tampil bila absen pernah dibuka, sedang terbuka, atau sudah ada absen', (tester) async {
      final env = dasar(
        pertemuan: [
          buatPertemuan(bukaKe: 1),
          buatPertemuan(kelas: 'B', absenDibuka: true, absenSampai: selesaiUji),
          buatPertemuan(kelas: 'C'),
        ],
      );
      env.repo.isiSlot(idProgramContoh, [buatSlot(), buatSlot(kelas: 'B'), buatSlot(kelas: 'C')]);
      env.isiPertemuanSaya('C_pu_1', absen: [buatAbsen('uid-peserta-1', pertemuanId: 'C_pu_1')]);
      await env.pasang(tester, lokasi: '/beranda');
      expect(find.text('Penalaran Umum, kelas C'), findsOneWidget);
      expect(find.text('Geser jadwal'), findsNothing);
    });

    test('bolehGeserFasilitator: program berakhir, belum terjadwal, absen belum dimuat, dan fase lewat', () {
      final program = programContoh();
      final p = buatPertemuan();
      final sekarang = mulaiUji.add(const Duration(minutes: 10));
      expect(bolehGeserFasilitator(program, p, sekarang, jumlahAbsen: 0), isTrue);
      expect(bolehGeserFasilitator(program, p, sekarang, jumlahAbsen: null), isFalse, reason: 'absen belum dimuat');
      expect(bolehGeserFasilitator(program, p, sekarang, jumlahAbsen: 1), isFalse);
      expect(bolehGeserFasilitator(program, buatPertemuan(jadwal: false), sekarang, jumlahAbsen: 0), isFalse);
      expect(bolehGeserFasilitator(program, buatPertemuan(bukaKe: 2), sekarang, jumlahAbsen: 0), isFalse);
      // Fase 1 berakhir 14 Maret 2027 pukul 24.00 WIB (15 Maret 00.00 WIB = 14 Maret 17.00 UTC).
      expect(bolehGeserFasilitator(program, p, DateTime.utc(2027, 3, 14, 16, 59), jumlahAbsen: 0), isTrue);
      expect(bolehGeserFasilitator(program, p, DateTime.utc(2027, 3, 14, 17), jumlahAbsen: 0), isFalse);
      // Program berakhir 26 April 2027 00.00 UTC.
      expect(bolehGeserFasilitator(program, buatPertemuan(fase: 3, mulai: DateTime.utc(2027, 4, 10, 1), selesai: DateTime.utc(2027, 4, 10, 3)), DateTime.utc(2027, 4, 26), jumlahAbsen: 0), isFalse);
    });
  });

  group('dialog', () {
    testWidgets('alur berhasil: jadwal sekarang, rentang fase, catatan alasan, payload, dan pesan', (tester) async {
      final env = dasar();
      env.fungsi.atur(Kontrak.callableKelolaPresensi, jawaban(mulai: wib(3, 13), selesai: wib(3, 15)), aksi: Kontrak.aksiKelolaPresensiGeserJadwal);
      env.tambahan.addAll(pemilih(tanggal: [DateTime.utc(2027, 3, 3)], jam: [const TimeOfDay(hour: 13, minute: 0), const TimeOfDay(hour: 15, minute: 0)]));
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, tombolGeser('A_pu_1'));

      expect(find.text('Geser jadwal'), findsWidgets);
      expect(find.text('Jadwal sekarang: Senin, 1 Maret 2027, 08.00 sampai 10.00\u00a0WIB'), findsOneWidget);
      expect(find.text('Jadwal baru harus di dalam Fase 1: 1 Maret 2027 sampai 14 Maret 2027.'), findsOneWidget);
      expect(find.textContaining('bisa dibaca semua akun portal yang sudah terverifikasi, termasuk peserta'), findsOneWidget);
      // Isian awal = jadwal sekarang: belum ada galat merah, tetapi belum bisa disimpan.
      expect(find.byKey(const Key('geser-galat-waktu')), findsNothing);
      expect(aktif(tester, tombolSimpan), isFalse);

      await ketuk(tester, find.text('Tanggal baru'));
      await ketuk(tester, find.text('Jam mulai (WIB)'));
      await ketuk(tester, find.text('Jam selesai (WIB)'));
      expect(find.text('Rabu, 3 Maret 2027'), findsOneWidget);
      expect(find.text('Durasi: 2 jam'), findsOneWidget);
      expect(aktif(tester, tombolSimpan), isFalse, reason: 'alasan masih kosong');

      await isiTeks(tester, find.byKey(const Key('geser-alasan')), '  Izin ');
      expect(find.text('Alasan minimal 5 karakter.'), findsOneWidget);
      expect(aktif(tester, tombolSimpan), isFalse);
      await isiTeks(tester, find.byKey(const Key('geser-alasan')), 'Pindah ke meet.google.com/abc-defg-hij');
      expect(find.text('Alasan tidak boleh memuat tautan rapat.'), findsOneWidget);
      expect(aktif(tester, tombolSimpan), isFalse);
      await isiTeks(tester, find.byKey(const Key('geser-alasan')), '  Bentrok dengan ujian sekolah.  ');
      expect(aktif(tester, tombolSimpan), isTrue);

      await ketuk(tester, tombolSimpan);
      final p = env.presensi(Kontrak.aksiKelolaPresensiGeserJadwal).single;
      expect(p.data, {
        'aksi': 'geserJadwal',
        'programId': idProgramContoh,
        'pertemuanId': 'A_pu_1',
        'mulaiMs': wib(3, 13).millisecondsSinceEpoch,
        'selesaiMs': wib(3, 15).millisecondsSinceEpoch,
        'alasan': 'Bentrok dengan ujian sekolah.',
      });
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Jadwal digeser.'), findsOneWidget);
    });

    testWidgets('jam selesai mengikuti jam mulai dengan lama yang sama, sampai dipilih sendiri (A-207)', (tester) async {
      final env = dasar(pertemuan: [buatPertemuan()]);
      env.tambahan.addAll(pemilih(jam: [for (final j in [13, 22, 23, 9]) TimeOfDay(hour: j, minute: 0), const TimeOfDay(hour: 11, minute: 30), const TimeOfDay(hour: 10, minute: 0)]));
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, tombolGeser('A_pu_1'));
      Future<void> mulai() => ketuk(tester, find.text('Jam mulai (WIB)'));

      await mulai();
      expect(isian('Jam selesai (WIB)', '15.00'), findsOneWidget);
      expect(find.text('Durasi: 2 jam'), findsOneWidget);
      expect(find.byKey(const Key('geser-galat-waktu')), findsNothing);
      await mulai();
      expect(isian('Jam selesai (WIB)', '00.00 (tengah malam)'), findsOneWidget);
      expect(find.text('Durasi: 2 jam'), findsOneWidget);
      // Dua jam dari 23.00 melewati tengah malam: jam selesai tidak ikut.
      await mulai();
      expect(isian('Jam selesai (WIB)', '00.00 (tengah malam)'), findsOneWidget);
      expect(find.text('Durasi: 1 jam'), findsOneWidget);
      await mulai();
      expect(isian('Jam selesai (WIB)', '11.00'), findsOneWidget, reason: 'lamanya tetap dari jadwal sekarang');
      await ketuk(tester, find.text('Jam selesai (WIB)'));
      await mulai();
      expect(isian('Jam mulai (WIB)', '10.00'), findsOneWidget);
      expect(isian('Jam selesai (WIB)', '11.30'), findsOneWidget, reason: 'sudah dipilih sendiri');
    });

    testWidgets('pemeriksaan lokal: waktu lampau, di luar fase, durasi; Batal tanpa panggilan', (tester) async {
      final env = dasar();
      env.tambahan.addAll(
        pemilih(
          tanggal: [DateTime.utc(2027, 3, 1), DateTime.utc(2027, 3, 15), DateTime.utc(2027, 3, 4)],
          jam: [const TimeOfDay(hour: 7, minute: 0), const TimeOfDay(hour: 8, minute: 0), const TimeOfDay(hour: 7, minute: 50)],
        ),
      );
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, tombolGeser('A_pu_1'));
      await isiTeks(tester, find.byKey(const Key('geser-alasan')), 'Bentrok dengan ujian sekolah.');

      // 1 Maret 07.00-08.00: sebelum jam server (08.10).
      await ketuk(tester, find.text('Tanggal baru'));
      await ketuk(tester, find.text('Jam mulai (WIB)'));
      await ketuk(tester, find.text('Jam selesai (WIB)'));
      expect(find.text('Jadwal baru harus setelah sekarang.'), findsOneWidget);
      expect(aktif(tester, tombolSimpan), isFalse);

      // 15 Maret: fase 2.
      await ketuk(tester, find.text('Tanggal baru'));
      expect(find.text('Waktu di luar rentang Fase 1.'), findsOneWidget);

      // 4 Maret 07.00-08.00 sah; lalu mulai 07.50 membuat durasi 10 menit.
      await ketuk(tester, find.text('Tanggal baru'));
      expect(find.byKey(const Key('geser-galat-waktu')), findsNothing);
      expect(aktif(tester, tombolSimpan), isTrue);
      await ketuk(tester, find.text('Jam mulai (WIB)'));
      expect(find.text('Durasi pertemuan harus 15 menit sampai 6 jam.'), findsOneWidget);

      await ketuk(tester, find.text('Batal'));
      await ketuk(tester, find.text('Buang'));
      expect(find.byType(Dialog), findsNothing);
      expect(env.presensi(Kontrak.aksiKelolaPresensiGeserJadwal), isEmpty);
    });

    testWidgets('peringatan bentrok dari server tampil sebelum dialog ditutup', (tester) async {
      final env = dasar();
      env.fungsi.atur(
        Kontrak.callableKelolaPresensi,
        jawaban(
          mulai: wib(3, 13),
          selesai: wib(3, 15),
          peringatan: [
            {'jenis': 'orang', 'ids': ['A_pu_1', 'B_pu_1'], 'uid': uidFasilitatorContoh},
          ],
        ),
        aksi: Kontrak.aksiKelolaPresensiGeserJadwal,
      );
      env.tambahan.addAll(pemilih(tanggal: [DateTime.utc(2027, 3, 3)], jam: [const TimeOfDay(hour: 13, minute: 0), const TimeOfDay(hour: 15, minute: 0)]));
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, tombolGeser('A_pu_1'));
      await ketuk(tester, find.text('Tanggal baru'));
      await ketuk(tester, find.text('Jam mulai (WIB)'));
      await ketuk(tester, find.text('Jam selesai (WIB)'));
      await isiTeks(tester, find.byKey(const Key('geser-alasan')), 'Bentrok dengan ujian sekolah.');
      await ketuk(tester, tombolSimpan);

      expect(find.text('Jadwal digeser'), findsOneWidget);
      expect(find.text('Jadwal baru: Rabu, 3 Maret 2027, 13.00 sampai 15.00\u00a0WIB'), findsOneWidget);
      expect(find.text('Jadwal baru bertabrakan'), findsOneWidget);
      expect(find.text('Dewi Contoh bertugas di Kelas A, Penalaran Umum, Fase 1 dan Kelas B, Penalaran Umum, Fase 1 pada waktu yang sama.'), findsOneWidget);
      expect(find.byKey(const Key('geser-sudah-ada-absen')), findsNothing);
      await ketuk(tester, find.byKey(const Key('geser-tutup')));
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Jadwal digeser.'), findsOneWidget);
    });

    /// Pertemuan 5 Maret 08.00-10.00 digeser ke 3 Maret 13.00-15.00, dan server memperingatkan bentrok.
    Future<LingkunganUji> geserBentrok(WidgetTester tester, {List<DateTime?> tanggal = const [], List<TimeOfDay?> jam = const []}) async {
      final env = dasar(
        pertemuan: [buatPertemuan(mulai: wib(5, 8), selesai: wib(5, 10)), buatPertemuan(kelas: 'B', mulai: wib(3, 14), selesai: wib(3, 16))],
      );
      env.fungsi.atur(
        Kontrak.callableKelolaPresensi,
        jawaban(
          mulai: wib(3, 13),
          selesai: wib(3, 15),
          peringatan: [
            {'jenis': 'orang', 'ids': ['A_pu_1', 'B_pu_1'], 'uid': uidFasilitatorContoh},
          ],
        ),
        aksi: Kontrak.aksiKelolaPresensiGeserJadwal,
      );
      env.tambahan.addAll(pemilih(tanggal: [DateTime.utc(2027, 3, 3), ...tanggal], jam: [const TimeOfDay(hour: 13, minute: 0), ...jam]));
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, tombolGeser('A_pu_1'));
      await ketuk(tester, find.text('Tanggal baru'));
      await ketuk(tester, find.text('Jam mulai (WIB)'));
      await isiTeks(tester, find.byKey(const Key('geser-alasan')), 'Bentrok dengan ujian sekolah.');
      await ketuk(tester, tombolSimpan);
      expect(find.text('Jadwal baru bertabrakan'), findsOneWidget);
      return env;
    }

    testWidgets('Geser lagi memakai jadwal yang baru tersimpan, jadi bisa kembali ke jam semula (A-207)', (tester) async {
      final env = await geserBentrok(tester, tanggal: [DateTime.utc(2027, 3, 5)], jam: [const TimeOfDay(hour: 8, minute: 0)]);
      await ketuk(tester, find.text('Geser lagi'));
      expect(find.text('Jadwal sekarang: Rabu, 3 Maret 2027, 13.00 sampai 15.00\u00a0WIB'), findsOneWidget);
      expect(tester.widget<TextField>(find.byKey(const Key('geser-alasan'))).controller!.text, isEmpty, reason: 'alasan ditulis lagi');
      expect(find.byKey(const Key('geser-galat-waktu')), findsNothing);

      env.fungsi.atur(Kontrak.callableKelolaPresensi, jawaban(mulai: wib(5, 8), selesai: wib(5, 10)), aksi: Kontrak.aksiKelolaPresensiGeserJadwal);
      await ketuk(tester, find.text('Tanggal baru'));
      await ketuk(tester, find.text('Jam mulai (WIB)'));
      expect(isian('Jam selesai (WIB)', '10.00'), findsOneWidget, reason: 'jam selesai mengikuti lagi');
      await isiTeks(tester, find.byKey(const Key('geser-alasan')), 'Kembali ke jadwal semula.');
      expect(aktif(tester, tombolSimpan), isTrue);
      await ketuk(tester, tombolSimpan);
      final kedua = env.presensi(Kontrak.aksiKelolaPresensiGeserJadwal).last.data as Map;
      expect(kedua['mulaiMs'], wib(5, 8).millisecondsSinceEpoch);
      expect(kedua['selesaiMs'], wib(5, 10).millisecondsSinceEpoch);
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Jadwal digeser.'), findsOneWidget);
    });

    testWidgets('Geser lagi ke jam yang baru tersimpan ditolak di layar (A-207)', (tester) async {
      await geserBentrok(tester, tanggal: [DateTime.utc(2027, 3, 5), DateTime.utc(2027, 3, 3)]);
      await ketuk(tester, find.text('Geser lagi'));
      await ketuk(tester, find.text('Tanggal baru'));
      expect(find.byKey(const Key('geser-galat-waktu')), findsNothing);
      await ketuk(tester, find.text('Tanggal baru'));
      expect(find.text('Jadwal baru sama dengan jadwal sekarang.'), findsOneWidget);
    });

    testWidgets('jadwal yang sudah tersimpan tetap dilaporkan, lewat Geser lagi lalu Tutup maupun tombol mundur (A-207)', (tester) async {
      await geserBentrok(tester);
      await ketuk(tester, find.text('Geser lagi'));
      expect(find.text('Batal'), findsNothing);
      await ketuk(tester, find.text('Tutup'));
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Jadwal digeser.'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await geserBentrok(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Jadwal digeser.'), findsOneWidget);
    });

    testWidgets('jam yang bertabrakan diperingatkan sebelum disimpan, tanpa memblokir (A-207)', (tester) async {
      final env = dasar();
      env.fungsi.atur(Kontrak.callableKelolaPresensi, jawaban(mulai: wib(1, 9), selesai: wib(1, 11)), aksi: Kontrak.aksiKelolaPresensiGeserJadwal);
      env.tambahan.addAll(pemilih(jam: [for (final j in [13, 9]) TimeOfDay(hour: j, minute: 0)]));
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, tombolGeser('A_pu_1'));
      Finder diTombol(String teks) => find.descendant(of: tombolSimpan, matching: find.text(teks));
      expect(find.text('Jam ini bertabrakan'), findsNothing, reason: 'jadwal sekarang memang sudah bertabrakan, tetapi belum diubah');
      await ketuk(tester, find.text('Jam mulai (WIB)'));
      expect(find.text('Jam ini bertabrakan'), findsNothing);
      expect(diTombol('Geser jadwal'), findsOneWidget);

      await ketuk(tester, find.text('Jam mulai (WIB)'));
      expect(find.text('Jam ini bertabrakan'), findsOneWidget);
      expect(find.text('Dewi Contoh bertugas di Kelas A, Penalaran Umum, Fase 1 dan Kelas B, Penalaran Umum, Fase 1 pada waktu yang sama.'), findsOneWidget);
      expect(find.text('Kamu tetap bisa menggeser, tetapi periksa dulu dengan pengajar yang bersangkutan.'), findsOneWidget);
      expect(env.fungsi.panggilan.where((p) => p.nama == Kontrak.callableKelolaPresensi), isEmpty);
      await isiTeks(tester, find.byKey(const Key('geser-alasan')), 'Bentrok dengan ujian sekolah.');
      expect(diTombol('Tetap geser'), findsOneWidget);
      await ketuk(tester, tombolSimpan);
      expect(env.presensi(Kontrak.aksiKelolaPresensiGeserJadwal), hasLength(1));
    });

    testWidgets('isian yang belum disimpan tidak dibuang tanpa bertanya, lewat Batal maupun tombol mundur (A-207)', (tester) async {
      final env = dasar();
      env.tambahan.addAll(pemilih(tanggal: [DateTime.utc(2027, 3, 1), DateTime.utc(2027, 3, 3)]));
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, tombolGeser('A_pu_1'));
      // Memilih tanggal yang sama tidak mengubah apa pun: langsung tertutup.
      await ketuk(tester, find.text('Tanggal baru'));
      await ketuk(tester, find.text('Batal'));
      expect(find.byType(Dialog), findsNothing);

      Finder tanya() => find.text('Buang perubahan?');
      await ketuk(tester, tombolGeser('A_pu_1'));
      await isiTeks(tester, find.byKey(const Key('geser-alasan')), 'Bentrok');
      await ketuk(tester, find.text('Batal'));
      expect(tanya(), findsOneWidget);
      expect(find.text('Jadwal baru dan alasannya belum disimpan.'), findsOneWidget);
      await ketuk(tester, find.descendant(of: find.byType(AlertDialog), matching: find.text('Batal')));
      expect(find.text('Bentrok'), findsOneWidget, reason: 'isian tetap ada');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tanya(), findsOneWidget);
      await ketuk(tester, find.text('Buang'));
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Jadwal digeser.'), findsNothing);

      // Hanya tanggalnya yang diubah.
      await ketuk(tester, tombolGeser('A_pu_1'));
      await ketuk(tester, find.text('Tanggal baru'));
      await ketuk(tester, find.text('Batal'));
      expect(tanya(), findsOneWidget);
    });

    testWidgets('galat server tampil di dialog; isian tetap, bisa dicoba lagi', (tester) async {
      final env = dasar();
      env.fungsi.aturGalat(
        Kontrak.callableKelolaPresensi,
        const GalatBimbel(kode: 'failed-precondition', pesan: 'Pertemuan ini sudah punya absen. Hubungi panitia.'),
        aksi: Kontrak.aksiKelolaPresensiGeserJadwal,
      );
      env.tambahan.addAll(pemilih(tanggal: [DateTime.utc(2027, 3, 3)]));
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, tombolGeser('A_pu_1'));
      await ketuk(tester, find.text('Tanggal baru'));
      await isiTeks(tester, find.byKey(const Key('geser-alasan')), 'Bentrok dengan ujian sekolah.');
      await ketuk(tester, tombolSimpan);
      expect(find.text('Pertemuan ini sudah punya absen. Hubungi panitia.'), findsOneWidget);
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('Rabu, 3 Maret 2027'), findsOneWidget);
      expect(aktif(tester, tombolSimpan), isTrue);
    });

    group('jawaban server hilang (A-201)', () {
      const alasan = 'Bentrok dengan ujian sekolah.';
      final baru = buatPertemuan(mulai: wib(3, 8), selesai: wib(3, 10));

      /// Dialog A_pu_1 dengan tanggal baru 3 Maret dan alasannya terisi; server menjawab menurut [jawab] (galat ke-n).
      Future<LingkunganUji> isi(WidgetTester tester, List<GalatBimbel> jawab, {List<DateTime?> tanggal = const []}) async {
        final env = dasar();
        var ke = 0;
        env.fungsi.aturDengan(Kontrak.callableKelolaPresensi, (_) => throw jawab[ke++], aksi: Kontrak.aksiKelolaPresensiGeserJadwal);
        env.tambahan.addAll(pemilih(tanggal: [DateTime.utc(2027, 3, 3), ...tanggal]));
        await env.pasang(tester, lokasi: '/beranda');
        await ketuk(tester, tombolGeser('A_pu_1'));
        await ketuk(tester, find.text('Tanggal baru'));
        await isiTeks(tester, find.byKey(const Key('geser-alasan')), alasan);
        return env;
      }

      const hilang = GalatBimbel(kode: 'deadline-exceeded', pesan: GalatBimbel.pesanTakTerjangkau);
      const sama = GalatBimbel(kode: 'failed-precondition', pesan: 'Jadwal baru sama dengan jadwal sekarang.');
      int terkirim(LingkunganUji env) => env.presensi(Kontrak.aksiKelolaPresensiGeserJadwal).length;

      testWidgets('jadwal yang ternyata tersimpan menutup dialog begitu tiba, tanpa kiriman kedua', (tester) async {
        final env = await isi(tester, const [hilang]);
        await ketuk(tester, tombolSimpan);
        expect(find.byType(Dialog), findsOneWidget);
        expect(find.textContaining('mungkin sudah tersimpan'), findsOneWidget);

        env.repo.isiPertemuan(idProgramContoh, [baru, buatPertemuan(kelas: 'B')]);
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        expect(find.text('Jadwal digeser.'), findsOneWidget);
        expect(terkirim(env), 1);
      });

      testWidgets('jadwal yang tiba sebelum tenggatnya habis: dialog langsung tertutup, tanpa pesan "sama"', (tester) async {
        final env = await isi(tester, const []);
        final jawab = Completer<Map<String, Object?>>();
        env.fungsi.aturDengan(Kontrak.callableKelolaPresensi, (_) => jawab.future, aksi: Kontrak.aksiKelolaPresensiGeserJadwal);
        await tester.tap(tombolSimpan);
        await tester.pump();
        env.repo.isiPertemuan(idProgramContoh, [baru, buatPertemuan(kelas: 'B')]);
        await tester.pump();
        await tester.pump();
        expect(find.text('Jadwal sekarang: Rabu, 3 Maret 2027, 08.00 sampai 10.00\u00a0WIB'), findsOneWidget);
        expect(find.byKey(const Key('geser-galat-waktu')), findsNothing);
        jawab.completeError(hilang);
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        expect(find.text('Jadwal digeser.'), findsOneWidget);
      });

      testWidgets('kiriman ulang yang ditolak karena jadwalnya sudah sama dianggap berhasil', (tester) async {
        final env = await isi(tester, const [hilang, sama]);
        await ketuk(tester, tombolSimpan);
        await ketuk(tester, tombolSimpan);
        expect(terkirim(env), 2);
        expect(find.byType(Dialog), findsNothing);
        expect(find.text('Jadwal digeser.'), findsOneWidget);
      });

      testWidgets('ditolak "sama" untuk waktu yang tidak pernah hilang jawabannya tetap galat', (tester) async {
        final env = await isi(tester, const [hilang, sama], tanggal: [DateTime.utc(2027, 3, 4)]);
        await ketuk(tester, tombolSimpan);
        await ketuk(tester, find.text('Tanggal baru'));
        expect(find.textContaining('mungkin sudah tersimpan'), findsNothing);
        await ketuk(tester, tombolSimpan);
        expect(terkirim(env), 2);
        expect(find.byType(Dialog), findsOneWidget);
        expect(find.text('Jadwal baru sama dengan jadwal sekarang.'), findsOneWidget);
      });

      testWidgets('pertanyaan Batal tidak menyebutnya belum disimpan, dan jawaban yang tiba selagi bertanya menutup keduanya', (tester) async {
        final env = await isi(tester, const [hilang]);
        await ketuk(tester, tombolSimpan);
        await ketuk(tester, find.text('Batal'));
        expect(find.text('Buang perubahan?'), findsOneWidget);
        expect(find.text('Jadwal baru dan alasannya belum disimpan.'), findsNothing);
        expect(find.text('Jadwal baru mungkin sudah tersimpan. Periksa jadwalnya di kartu pertemuan sesudah dialog ini ditutup.'), findsOneWidget);
        env.repo.isiPertemuan(idProgramContoh, [baru, buatPertemuan(kelas: 'B')]);
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('Jadwal digeser.'), findsOneWidget);
      });
    });

    testWidgets('"Jadwal sekarang" mengikuti pertemuan terbaru yang digeser orang lain (A-201)', (tester) async {
      final env = dasar();
      env.tambahan.addAll(pemilih(tanggal: [DateTime.utc(2027, 3, 5)]));
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, tombolGeser('A_pu_1'));
      env.repo.isiPertemuan(idProgramContoh, [buatPertemuan(mulai: wib(3, 13), selesai: wib(3, 15)), buatPertemuan(kelas: 'B')]);
      await tester.pumpAndSettle();
      expect(find.text('Jadwal sekarang: Rabu, 3 Maret 2027, 13.00 sampai 15.00\u00a0WIB'), findsOneWidget);
      expect(isian('Tanggal baru', 'Rabu, 3 Maret 2027'), findsOneWidget, reason: 'isian yang belum disentuh ikut');
      expect(isian('Jam mulai (WIB)', '13.00'), findsOneWidget);

      // Isian yang sudah diubah tidak ditimpa.
      await ketuk(tester, find.text('Tanggal baru'));
      env.repo.isiPertemuan(idProgramContoh, [buatPertemuan(mulai: wib(4, 9), selesai: wib(4, 11)), buatPertemuan(kelas: 'B')]);
      await tester.pumpAndSettle();
      expect(find.text('Jadwal sekarang: Kamis, 4 Maret 2027, 09.00 sampai 11.00\u00a0WIB'), findsOneWidget);
      expect(isian('Tanggal baru', 'Jumat, 5 Maret 2027'), findsOneWidget);
      expect(isian('Jam mulai (WIB)', '13.00'), findsOneWidget);
    });

    testWidgets('riwayat sudah ${Kontrak.batasRiwayatJadwalMaks}: dialog menjelaskan dan tidak bisa disimpan', (tester) async {
      final penuh = denganRiwayat(buatPertemuan(), [for (var i = 0; i < Kontrak.batasRiwayatJadwalMaks; i++) geserContoh()]);
      final env = dasar(pertemuan: [penuh, buatPertemuan(kelas: 'B')]);
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, tombolGeser('A_pu_1'));
      expect(find.text('Jadwal pertemuan ini sudah digeser 20 kali. Hubungi panitia.'), findsOneWidget);
      expect(aktif(tester, tombolSimpan), isFalse);
      final isian = find.descendant(of: find.byType(Dialog), matching: find.byType(OutlinedButton));
      expect(isian, findsNWidgets(3));
      for (final e in isian.evaluate()) {
        expect((e.widget as OutlinedButton).onPressed, isNull, reason: 'pemilih tanggal dan jam terkunci');
      }
    });
  });

  group('tanda Jadwal digeser', () {
    testWidgets('di kartu fasilitator selama geser terakhir masih berlaku', (tester) async {
      final env = dasar(
        pertemuan: [
          denganRiwayat(buatPertemuan(), [geserContoh()]),
          // Jadwal B sudah diubah lagi sesudah geser: tanda tidak tampil.
          denganRiwayat(buatPertemuan(kelas: 'B'), [geserContoh(mulaiBaru: DateTime.utc(2027, 3, 2, 1))]),
        ],
      );
      await env.pasang(tester, lokasi: '/beranda', lebar: 1280, tinggi: 1600);
      expect(find.text('Jadwal digeser'), findsOneWidget);
      expect(find.text('Semula Minggu, 28 Februari 2027, 08.00 sampai 10.00\u00a0WIB.'), findsOneWidget);
      expect(find.text('Alasan: Bentrok dengan ujian sekolah.'), findsOneWidget);
      expect(find.byKey(const ValueKey('jadwal-digeser-A_pu_1')), findsOneWidget);
      expect(find.byKey(const ValueKey('jadwal-digeser-B_pu_1')), findsNothing);
    });
  });

  group('ukuran layar dan skala teks', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        final nama = '${lebar.toInt()}x${tinggi.toInt()} skala $skala';

        testWidgets('dialog geser jadwal, $nama', (tester) async {
          final env = dasar(
            pertemuan: [denganRiwayat(buatPertemuan(), [geserContoh()]), buatPertemuan(kelas: 'B', mulai: wib(3, 14), selesai: wib(3, 16))],
          );
          env.tambahan.addAll(pemilih(tanggal: [DateTime.utc(2027, 3, 3)], jam: [const TimeOfDay(hour: 13, minute: 0), const TimeOfDay(hour: 23, minute: 30)]));
          await env.pasang(tester, lokasi: '/beranda', lebar: lebar, tinggi: tinggi, skala: skala);
          await tester.ensureVisible(find.byKey(const ValueKey('jadwal-digeser-A_pu_1')));
          await tester.pumpAndSettle();
          expect(find.text('Jadwal digeser'), findsOneWidget);
          await ketuk(tester, tombolGeser('A_pu_1'));
          await ketuk(tester, find.text('Tanggal baru'));
          await ketuk(tester, find.text('Jam mulai (WIB)'));
          expect(find.text('Jam ini bertabrakan'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await ketuk(tester, find.text('Jam selesai (WIB)'));
          await isiTeks(tester, find.byKey(const Key('geser-alasan')), 'Izin');
          // Galat waktu (durasi > 6 jam) dan galat alasan tampil tanpa meluap; tombol aksi tetap terlihat di bawah.
          expect(find.text('Durasi pertemuan harus 15 menit sampai 6 jam.'), findsOneWidget);
          expect(find.text('Alasan minimal 5 karakter.'), findsOneWidget);
          expect(tombolSimpan.hitTestable(), findsOneWidget);
          expect(find.widgetWithText(TextButton, 'Batal').hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
        });

        testWidgets('tanda Jadwal digeser dengan alasan panjang, $nama', (tester) async {
          tester.view.physicalSize = Size(lebar, tinggi);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final p = denganRiwayat(buatPertemuan(), [geserContoh(alasan: 'Narasumber berhalangan karena ${'urusan keluarga yang mendesak ' * 5}'.trim())]);
          await tester.pumpWidget(
            MaterialApp(
              theme: temaUji,
              builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(skala)), child: child!),
              home: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(Jarak.s4),
                  child: TandaJadwalDigeser(pertemuan: p),
                ),
              ),
            ),
          );
          expect(find.text('Jadwal digeser'), findsOneWidget);
          expect(find.textContaining('Semula Minggu, 28 Februari 2027'), findsOneWidget);
          expect(find.textContaining('Alasan: Narasumber berhalangan'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
