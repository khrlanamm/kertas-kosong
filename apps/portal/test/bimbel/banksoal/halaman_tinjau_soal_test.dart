import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_bank.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';

import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../rute/bantu_rute.dart';
import 'bantu_bank.dart';
import '../bantu/bantu_telusur.dart';

SoalBank _diajukan() => butirBank('pilihan ganda draf', id: 'd1', timpa: {'status': 'diajukan', 'teks': 'Berapakah hasil 6 kali 7?', 'pembahasan': 'Enam kali tujuh sama dengan empat puluh dua.'});
SoalBank _diajukanTanpaKunci() => butirBank('pilihan ganda draf', id: 'd2', timpa: {'status': 'diajukan', 'kunci': ''});
SoalBank _revisi() => butirBank('pilihan ganda draf', id: 'r1', timpa: {'status': 'perlu_revisi', 'catatanAdmin': 'Kunci jawaban keliru.'});
SoalBank _disetujui() => butirBank('disetujui dengan stimulus dan jejak pemakaian', id: 's5');
SoalBank _draf() => butirBank('pilihan ganda draf', id: 'f1');

Future<HasilPasang> _pasang(
  WidgetTester tester,
  String id, {
  List<SoalBank>? soal,
  FakeTulisBank? tulis,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  bool tunggu = true,
}) => pasangBank(
  tester,
  awal: '/admin/bank-soal/$id',
  admin: true,
  tulis: tulis,
  lebar: lebar,
  tinggi: tinggi,
  skala: skala,
  tunggu: tunggu,
  isi: (r) {
    if (soal != null) r.isiBankSoalSemua(soal);
    for (final s in StatusBank.values) {
      r.isiBankSoalStatus(s, const []);
    }
  },
);

final _semua = [_diajukan(), _diajukanTanpaKunci(), _revisi(), _disetujui(), _draf()];

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('tampilan', () {
    testWidgets('soal diajukan: pratinjau seperti peserta dengan kunci dan pembahasan', (tester) async {
      await _pasang(tester, 'd1', soal: _semua);
      expect(find.text('Tinjau soal'), findsOneWidget);
      expect(find.text('Diajukan'), findsOneWidget);
      expect(find.text('Pengetahuan Kuantitatif'), findsOneWidget);
      expect(find.text('Penulis: Budi Contoh'), findsOneWidget);
      expect(find.text('Tampilan peserta (dengan kunci dan pembahasan)'), findsOneWidget);
      expect(find.text('Berapakah hasil 6 kali 7?'), findsOneWidget);
      expect(find.text('Pembahasan'), findsOneWidget);
      expect(find.text('Enam kali tujuh sama dengan empat puluh dua.'), findsOneWidget);
      // Lima pilihan tampil dan pilihan benar memakai penanda selain warna.
      for (final o in ['3', '4', '5', '6', '7']) {
        expect(find.textContaining(o), findsWidgets);
      }
    });

    testWidgets('soal disetujui menampilkan bacaan, kelompok, tingkat, dan pemakaian di tryout', (tester) async {
      await _pasang(tester, 's5', soal: _semua);
      expect(find.text('Disetujui'), findsOneWidget);
      expect(find.text('Bacaan'), findsOneWidget);
      expect(find.text('Kelompok: g1 · Tingkat: sedang'), findsOneWidget);
      expect(find.textContaining('Sudah dipakai di 1 tryout: Tryout UTBK 1'), findsOneWidget);
    });

    testWidgets('perlu revisi menampilkan catatan admin', (tester) async {
      await _pasang(tester, 'r1', soal: _semua);
      expect(find.text('Perlu revisi'), findsOneWidget);
      expect(find.text('Kunci jawaban keliru.'), findsOneWidget);
    });

    testWidgets('penulis yang sudah dianonimkan', (tester) async {
      await _pasang(tester, 'x', soal: [butirBank('dianonimkan setelah penulis menghapus akun', id: 'x')]);
      expect(find.text('Penulis: Penulis tidak diketahui'), findsOneWidget);
    });

    testWidgets('memuat, galat, dan tidak ditemukan', (tester) async {
      final h = await _pasang(tester, 'd1', tunggu: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Memuat soal'), findsOneWidget);
      h.repo.gagal(KunciRepo.bankSoalSemua, FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
      await tester.pumpAndSettle();
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      h.repo.isiBankSoalSemua(_semua);
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Berapakah hasil 6 kali 7?'), findsOneWidget);

      await _pasang(tester, 'tidak-ada', soal: _semua);
      expect(find.text('Soal tidak ditemukan.'), findsOneWidget);
    });

    testWidgets('tombol kembali menuju antrean', (tester) async {
      final h = await _pasang(tester, 'd1', soal: _semua);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal');
    });
  });

  group('tindakan menurut status', () {
    for (final (nama, id, ada, tiada) in [
      ('diajukan', 'd1', ['Ubah isi', 'Minta revisi', 'Setujui'], ['Kembalikan ke diajukan']),
      ('perlu revisi', 'r1', ['Ubah isi', 'Kembalikan ke diajukan'], ['Setujui', 'Minta revisi']),
      ('disetujui', 's5', ['Ubah isi', 'Minta revisi', 'Kembalikan ke diajukan'], ['Setujui']),
      ('draf', 'f1', ['Ubah isi'], ['Setujui', 'Minta revisi', 'Kembalikan ke diajukan']),
    ]) {
      testWidgets('$nama: tombol yang tersedia', (tester) async {
        await _pasang(tester, id, soal: _semua);
        for (final t in ada) {
          expect(tombolBank(t), findsOneWidget, reason: t);
        }
        for (final t in tiada) {
          expect(tombolBank(t), findsNothing, reason: t);
        }
      });
    }
  });

  group('setujui', () {
    testWidgets('menulis status disetujui dengan peninjau dan waktu server', (tester) async {
      final h = await _pasang(tester, 'd1', soal: _semua);
      await tester.tap(tombolBank('Setujui'));
      await tester.pumpAndSettle();
      final t = h.tulis.tulisan.single;
      expect(t.aksi, 'setujui');
      expect(t.id, 'd1');
      expect(t.payload['status'], 'disetujui');
      expect(t.payload['ditinjauOleh'], uidAdminContoh);
      expect(t.payload['ditinjauPada'], isA<FieldValue>());
      expect(t.payload['diperbarui'], isA<FieldValue>());
      expect(find.text('Soal disetujui.'), findsOneWidget);
    });

    testWidgets('soal yang belum lengkap tidak disetujui', (tester) async {
      final h = await _pasang(tester, 'd2', soal: _semua);
      await tester.tap(tombolBank('Setujui'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Soal belum lengkap, jadi belum bisa disetujui.'), findsOneWidget);
      expect(h.tulis.tulisan, isEmpty);
    });

    testWidgets('galat tulis: pesan Indonesia dan tombol aktif lagi', (tester) async {
      final tulis = FakeTulisBank()..galat = const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.');
      await _pasang(tester, 'd1', soal: _semua, tulis: tulis);
      await tester.tap(tombolBank('Setujui'));
      await tester.pumpAndSettle();
      expect(find.text('Gagal menyetujui: Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(tombolBank('Setujui')).onPressed, isNotNull);
    });
  });

  group('minta revisi', () {
    testWidgets('tanpa catatan ditolak dan dialog tetap terbuka', (tester) async {
      final h = await _pasang(tester, 'd1', soal: _semua);
      await tester.tap(tombolBank('Minta revisi'));
      await tester.pumpAndSettle();
      expect(find.text('Catatan revisi'), findsOneWidget);
      await tester.tap(tombolBank('Kirim revisi'));
      await tester.pumpAndSettle();
      expect(find.text('Catatan revisi wajib diisi.'), findsOneWidget);
      expect(h.tulis.tulisan, isEmpty);
      // Hanya spasi sama dengan kosong.
      await tester.enterText(find.byType(TextField), '   ');
      await tester.tap(tombolBank('Kirim revisi'));
      await tester.pumpAndSettle();
      expect(find.text('Catatan revisi wajib diisi.'), findsOneWidget);
      expect(h.tulis.tulisan, isEmpty);
    });

    testWidgets('catatan terlalu panjang ditolak', (tester) async {
      final h = await _pasang(tester, 'd1', soal: _semua);
      await tester.tap(tombolBank('Minta revisi'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'x' * 501);
      await tester.tap(tombolBank('Kirim revisi'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Catatan terlalu panjang'), findsOneWidget);
      expect(h.tulis.tulisan, isEmpty);
    });

    testWidgets('dengan catatan: status perlu_revisi, catatanAdmin, dan peninjau', (tester) async {
      final h = await _pasang(tester, 'd1', soal: _semua);
      await tester.tap(tombolBank('Minta revisi'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '  Pembahasan perlu diperjelas.  ');
      await tester.tap(tombolBank('Kirim revisi'));
      await tester.pumpAndSettle();
      final t = h.tulis.tulisan.single;
      expect(t.aksi, 'mintaRevisi');
      expect(t.payload['status'], 'perlu_revisi');
      expect(t.payload['catatanAdmin'], 'Pembahasan perlu diperjelas.');
      expect(t.payload['ditinjauOleh'], uidAdminContoh);
      expect(find.text('Permintaan revisi dikirim ke penulis.'), findsOneWidget);
    });

    testWidgets('batal tidak menulis apa pun', (tester) async {
      final h = await _pasang(tester, 'd1', soal: _semua);
      await tester.tap(tombolBank('Minta revisi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(h.tulis.tulisan, isEmpty);
    });
  });

  group('kembalikan ke diajukan', () {
    testWidgets('konfirmasi lalu status diajukan', (tester) async {
      final h = await _pasang(tester, 'r1', soal: _semua);
      await tester.tap(tombolBank('Kembalikan ke diajukan'));
      await tester.pumpAndSettle();
      expect(find.text('Kembalikan ke antrean?'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(h.tulis.tulisan, isEmpty);
      await tester.tap(tombolBank('Kembalikan ke diajukan'));
      await tester.pumpAndSettle();
      await tester.tap(tombolBank('Kembalikan'));
      await tester.pumpAndSettle();
      expect(h.tulis.tulisan.single.aksi, 'kembalikanKeDiajukan');
      expect(h.tulis.tulisan.single.payload['status'], 'diajukan');
    });

    testWidgets('butir yang sudah dipakai diperingatkan', (tester) async {
      await _pasang(tester, 's5', soal: _semua);
      await tester.tap(tombolBank('Kembalikan ke diajukan'));
      await tester.pumpAndSettle();
      expect(find.textContaining('sudah dipakai di 1 tryout'), findsOneWidget);
    });
  });

  group('ubah isi', () {
    testWidgets('admin mengubah isi tanpa mengubah status', (tester) async {
      final h = await _pasang(tester, 'd1', soal: _semua);
      await tester.tap(tombolBank('Ubah isi'));
      await tester.pumpAndSettle();
      expect(find.text('Admin bebas mengubah isi soal. Gambar baru tidak bisa diunggah dari sini; minta penulis menggantinya bila perlu.'), findsOneWidget);
      expect(tombolBank('Setujui'), findsNothing, reason: 'tindakan tinjau tersembunyi selama mengubah');
      await isiKolom(tester, 'Pertanyaan', 'Berapakah hasil 6 kali 8?');
      await ketuk(tester, tombolBank('Simpan perubahan'));
      final t = h.tulis.tulisan.single;
      expect(t.aksi, 'ubahAdmin');
      expect(t.id, 'd1');
      expect(t.payload['teks'], 'Berapakah hasil 6 kali 8?');
      expect(t.payload.containsKey('status'), isFalse);
      expect(t.payload['diperbarui'], isA<FieldValue>());
      expect(find.text('Perubahan soal tersimpan.'), findsOneWidget);
      expect(find.text('Simpan perubahan'), findsNothing, reason: 'kembali ke tampilan tinjau');
    });

    testWidgets('validasi lokal sama: teks kosong ditolak', (tester) async {
      final h = await _pasang(tester, 'd1', soal: _semua);
      await tester.tap(tombolBank('Ubah isi'));
      await tester.pumpAndSettle();
      await isiKolom(tester, 'Pertanyaan', '');
      await ketuk(tester, tombolBank('Simpan perubahan'));
      expect(find.text('Teks soal masih kosong.'), findsOneWidget);
      expect(h.tulis.tulisan, isEmpty);
    });

    testWidgets('batal dengan perubahan meminta konfirmasi', (tester) async {
      final h = await _pasang(tester, 'd1', soal: _semua);
      await tester.tap(tombolBank('Ubah isi'));
      await tester.pumpAndSettle();
      await isiKolom(tester, 'Pertanyaan', 'Diubah sebentar');
      await ketuk(tester, tombolBank('Batal'));
      expect(find.text('Buang perubahan?'), findsOneWidget);
      await tester.tap(find.text('Buang'));
      await tester.pumpAndSettle();
      expect(h.tulis.tulisan, isEmpty);
      expect(find.text('Berapakah hasil 6 kali 7?'), findsOneWidget, reason: 'isi asli tetap');
    });

    testWidgets('admin tidak bisa mengunggah gambar: pesan tanpa membuka pemilih berkas', (tester) async {
      final h = await _pasang(tester, 'd1', soal: _semua);
      await tester.tap(tombolBank('Ubah isi'));
      await tester.pumpAndSettle();
      await ketuk(tester, find.text('Gambar').at(1));
      expect(find.text('Admin tidak bisa mengunggah gambar ke bank soal. Minta penulis soal yang menggantinya.'), findsOneWidget);
      expect(h.tulis.unggahan, isEmpty);
    });

    testWidgets('galat simpan: pesan dan tetap dalam mode ubah', (tester) async {
      final tulis = FakeTulisBank()..galat = const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);
      await _pasang(tester, 'd1', soal: _semua, tulis: tulis);
      await tester.tap(tombolBank('Ubah isi'));
      await tester.pumpAndSettle();
      await ketuk(tester, tombolBank('Simpan perubahan'));
      expect(find.text('Gagal menyimpan: ${GalatBimbel.pesanTakTerjangkau}'), findsOneWidget);
      expect(find.text('Simpan perubahan'), findsOneWidget);
    });
  });

  group('ukuran layar dan skala teks', () {
    // Isi khas tiap soal contoh: d1 diajukan, s5 disetujui dan sudah dipakai, r1 perlu revisi.
    const isiStatus = <String, List<String>>{
      'd1': ['Diajukan', 'Berapakah hasil 6 kali 7?', 'Enam kali tujuh sama dengan empat puluh dua.', 'Minta revisi', 'Setujui'],
      's5': ['Disetujui', 'Sudah dipakai di 1 tryout: Tryout UTBK 1', 'Berapakah 2 + 2?', 'Kembalikan ke diajukan', 'Minta revisi'],
      'r1': ['Perlu revisi', 'Catatan dari admin', 'Kunci jawaban keliru.', 'Berapakah 2 + 2?', 'Kembalikan ke diajukan'],
    };
    for (final (l, t) in ukuranLayar) {
      for (final skala in skalaTeks) {
        for (final id in ['d1', 's5', 'r1']) {
          testWidgets('tinjau $id ${l.toInt()}x${t.toInt()} skala $skala tanpa overflow', (tester) async {
            await _pasang(tester, id, soal: _semua, lebar: l, tinggi: t, skala: skala);
            // Telusuri halaman tinjau bertahap: kepala, tampilan peserta, dan tombol keputusan yang sesuai statusnya.
            final h = await telusuriSemua(tester);
            expect(h.teks, containsAll(['Tinjau soal', 'Penulis: Budi Contoh', 'Tampilan peserta (dengan kunci dan pembahasan)', 'Pembahasan', 'Ubah isi', ...isiStatus[id]!]), reason: id);
          });
        }
        testWidgets('ubah isi ${l.toInt()}x${t.toInt()} skala $skala tanpa overflow', (tester) async {
          await _pasang(tester, 's5', soal: _semua, lebar: l, tinggi: t, skala: skala);
          await tester.tap(tombolBank('Ubah isi'));
          await tester.pumpAndSettle();
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Admin bebas mengubah isi soal. Gambar baru tidak bisa diunggah dari sini; minta penulis menggantinya bila perlu.',
            'Tipe soal',
            'Pilihan A',
            'Pilihan E',
            'Pengelompokan',
            'Tingkat kesulitan (opsional)',
            'Pratinjau (seperti dilihat peserta, dengan kunci)',
            'Dua ditambah dua sama dengan empat.',
            'Batal',
            'Simpan perubahan',
          ]));
        });
        testWidgets('dialog revisi ${l.toInt()}x${t.toInt()} skala $skala tanpa overflow', (tester) async {
          await _pasang(tester, 'd1', soal: _semua, lebar: l, tinggi: t, skala: skala);
          await tester.tap(tombolBank('Minta revisi'));
          await tester.pumpAndSettle();
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Tulis bagian yang perlu diperbaiki. Penulis akan membaca catatan ini.',
            'Catatan revisi',
            'Batal',
            'Kirim revisi',
          ]));
        });
      }
    }
  });
}
