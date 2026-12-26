import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/bimbel/banksoal/modul_bank.dart';
import 'package:portal/halaman/bimbel/banksoal/penyedia_bank.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';

import 'bantu/bantu_siklus.dart';
import 'bantu/fake_repo_bimbel.dart' show KunciRepo;
import 'bantu/fixture_bimbel.dart';

// Siklus hidup provider data bimbel (temuan 0 dan 11). Rules menolak pembacaan tanpa login dan pendengar Firestore yang ditolak
// berakhir selamanya. Sebelum perbaikan, provider stream tidak terikat akun: keluar lalu masuk lagi (atau akun lain) di tab
// yang sama meninggalkan `AsyncError(permission-denied)` permanen, sehingga peserta melihat "Program belum bisa dibuka".
// Tes memakai repo penjaga (bantu_siklus.dart) yang meniru rules, karena `FakeRepoBimbel` biasa tidak pernah memutus aliran.

/// Beri kesempatan stream dan provider turunan memproses peristiwa.
Future<void> tunggu() async {
  for (var i = 0; i < 8; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// Seperti [tunggu] di dalam `testWidgets`, yang dipakai karena waktunya bisa dimajukan.
Future<void> _rampung(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 1));
  }
}

/// Berlangganan supaya provider tetap hidup; kembalikan pembaca nilai terakhir dan penutup langganan.
({T Function() baca, void Function() tutup}) _pantau<T>(ProviderContainer c, ProviderListenable<T> provider) {
  final langganan = c.listen(provider, (_, _) {});
  addTearDown(langganan.close);
  return (baca: () => langganan.read(), tutup: langganan.close);
}

/// Satu provider data yang diuji: cara membacanya, cara mengisi sumbernya, dan apakah harus dilepas saat tak ditonton.
class _Kasus {
  _Kasus(this.nama, this.provider, this.isi, {this.dilepas = true, this.pendengar = 1}) : ditahan = Duration.zero, cbt = false;

  /// Provider portal CBT: isinya kosong ([RepoCbtDijaga]).
  _Kasus.cbt(this.nama, this.provider, {this.ditahan = Duration.zero}) : isi = _kosong, dilepas = true, pendengar = 1, cbt = true;

  static void _kosong(DuniaAkun _) {}

  final String nama;
  final ProviderListenable<AsyncValue<Object?>> Function() provider;
  final void Function(DuniaAkun dunia) isi;

  /// `autoDispose`: pendengarnya harus dilepas begitu tidak ada yang menonton.
  final bool dilepas;

  /// Lama pendengarnya masih dipakai lagi sesudah layarnya ditutup (`tahanSebentar`).
  final Duration ditahan;

  /// Pendengar Firestore yang dibuka selama provider ditonton.
  final int pendengar;
  final bool cbt;
}

const _pid = 'p1';
const _tryout = 'u1';
const _semenit = Duration(minutes: 1);

List<_Kasus> _semuaKasus() => [
  _Kasus('programBimbelProvider', () => programBimbelProvider(_pid), (d) => d.repo.isiProgram(_pid, ProgramBimbel(id: _pid, judul: 'Satu'))),
  _Kasus('pendaftarProgramProvider (aktif)', () => pendaftarProgramProvider(_pid), (d) => d.repo.isiPendaftarProgram(_pid, [pendaftarContoh()])),
  _Kasus('pendaftarDitolakProgramProvider', () => pendaftarDitolakProgramProvider(_pid), (d) => d.ditolak.isi(_pid, [pendaftarContoh()])),
  _Kasus('slotProgramProvider', () => slotProgramProvider(_pid), (d) => d.repo.isiSlot(_pid, [slotContoh()])),
  _Kasus('pertemuanProgramProvider', () => pertemuanProgramProvider(_pid), (d) => d.repo.isiPertemuan(_pid, [pertemuanContoh()])),
  _Kasus('meetProgramProvider', () => meetProgramProvider(_pid), (d) => d.repo.isiMeet(_pid, [meetContoh()])),
  _Kasus('programAdminProvider', () => programAdminProvider, (d) => d.repo.isiProgramAdmin([programContoh()])),
  // Daftar program terbit dipakai bergantian oleh halaman daftar dan halaman daftar peran: tidak perlu dilepas.
  _Kasus('programTerbitBimbelProvider', () => programTerbitBimbelProvider, (d) => d.repo.isiProgramTerbit([programContoh()]), dilepas: false),
  _Kasus('bankSoalSemuaProvider', () => bankSoalSemuaProvider, (d) => d.repo.isiBankSoalSemua([soalBankContoh()])),
  // Bank soal dan daftar program (urutan mapel).
  _Kasus('susunanBankProvider', () => susunanBankProvider, (d) => d.repo.isiBankSoalSemua([soalBankContoh()]), pendengar: 2),
  // Provider portal CBT (A-228). Soal, sesi, dan daftar akun bisa ribuan bacaan, jadi bolak-balik antar tab memakai lagi yang sama.
  _Kasus.cbt('semuaUjianProvider', () => semuaUjianProvider),
  _Kasus.cbt('ujianProvider', () => ujianProvider(_tryout)),
  _Kasus.cbt('soalProvider', () => soalProvider(_tryout), ditahan: _semenit),
  _Kasus.cbt('stimulusProvider', () => stimulusProvider(_tryout), ditahan: _semenit),
  _Kasus.cbt('sesiUjianProvider', () => sesiUjianProvider(_tryout), ditahan: _semenit),
  _Kasus.cbt('olahanSkorProvider', () => olahanSkorProvider(_tryout), ditahan: _semenit),
  _Kasus.cbt('semuaProgramProvider', () => semuaProgramProvider),
  _Kasus.cbt('semuaPenggunaProvider', () => semuaPenggunaProvider, ditahan: const Duration(minutes: 5)),
];

(DuniaAkun, ProviderContainer) _siapkan(_Kasus kasus) {
  final dunia = DuniaAkun();
  addTearDown(dunia.tutup);
  kasus.isi(dunia);
  final c = ProviderContainer(overrides: [...dunia.overrides, if (kasus.cbt) repoProvider.overrideWithValue(RepoCbtDijaga(dunia.penjaga))]);
  addTearDown(c.dispose);
  return (dunia, c);
}

void main() {
  for (final kasus in _semuaKasus()) {
    group(kasus.nama, () {
      // Provider portal CBT dibuka tanpa memeriksa akun: halamannya tidak pernah tampil sebelum masuk.
      if (!kasus.cbt) {
        test('tanpa akun: tidak ada pendengar yang dibuka (tidak ditolak rules) dan tetap memuat', () async {
          final (dunia, c) = _siapkan(kasus);
          final baca = _pantau(c, kasus.provider()).baca;
          await tunggu();
          expect(dunia.penjaga.dibuka, isEmpty, reason: 'pendengar tanpa akun ditolak rules dan mati selamanya');
          expect(baca().isLoading, isTrue);
          expect(baca().hasError, isFalse);
        });
      }

      test('keluar lalu masuk akun lain: terbaca lagi, galat izin akun sebelumnya tidak menempel', () async {
        final (dunia, c) = _siapkan(kasus);
        final baca = _pantau(c, kasus.provider()).baca;
        dunia.masuk('uid-a');
        await tunggu();
        expect(baca().hasValue, isTrue, reason: 'syarat tes: akun pertama membaca data');
        expect(baca().hasError, isFalse);

        dunia.keluar();
        await tunggu();

        dunia.masuk('uid-b');
        await tunggu();
        expect(baca().hasError, isFalse, reason: 'galat permission-denied dari sesi sebelumnya masih menempel: ${baca().error}');
        expect(baca().isLoading, isFalse);
        expect(baca().hasValue, isTrue);
      });

      test('keluar lalu masuk lagi sebagai akun yang sama juga membaca ulang', () async {
        final (dunia, c) = _siapkan(kasus);
        final baca = _pantau(c, kasus.provider()).baca;
        dunia.masuk('uid-a');
        await tunggu();
        dunia.keluar();
        await tunggu();
        dunia.masuk('uid-a');
        await tunggu();
        expect(baca().hasError, isFalse, reason: '${baca().error}');
        expect(baca().hasValue, isTrue);
      });

      test('aliran login null lebih dulu daripada matinya pendengar: hasilnya sama', () async {
        final (dunia, c) = _siapkan(kasus);
        final baca = _pantau(c, kasus.provider()).baca;
        dunia.masuk('uid-a');
        await tunggu();
        dunia.keluar(authDulu: true);
        await tunggu();
        dunia.masuk('uid-b');
        await tunggu();
        expect(baca().hasError, isFalse, reason: '${baca().error}');
        expect(baca().hasValue, isTrue);
      });

      if (kasus.ditahan > Duration.zero) {
        testWidgets('dipakai lagi sebentar sesudah layarnya ditutup, lalu dilepas', (t) async {
          final (dunia, c) = _siapkan(kasus);
          dunia.masuk('uid-a');
          _pantau(c, authProvider);
          await _rampung(t);
          final pertama = _pantau(c, kasus.provider());
          await _rampung(t);
          expect(dunia.penjaga.aktif, 1, reason: 'syarat tes: pendengar hidup selama ditonton');

          pertama.tutup();
          await t.pump(kasus.ditahan ~/ 2);
          final kedua = _pantau(c, kasus.provider());
          await t.pump(kasus.ditahan * 2);
          expect(dunia.penjaga.dibuka, hasLength(1), reason: 'dibuka lagi sebelum waktunya habis: pendengar yang sama');
          expect(kedua.baca().hasValue, isTrue);

          kedua.tutup();
          await t.pump(kasus.ditahan - const Duration(seconds: 1));
          expect(dunia.penjaga.aktif, 1);
          await t.pump(const Duration(seconds: 1));
          await _rampung(t);
          expect(dunia.penjaga.aktif, 0, reason: 'pendengar menumpuk walau layarnya sudah ditutup');
          c.dispose();
        });

        testWidgets('akun yang keluar selagi ditahan: tidak ada pendengar yang tersisa', (t) async {
          final (dunia, c) = _siapkan(kasus);
          dunia.masuk('uid-a');
          _pantau(c, authProvider);
          await _rampung(t);
          final p = _pantau(c, kasus.provider());
          await _rampung(t);
          p.tutup();
          await t.pump(const Duration(seconds: 1));
          dunia.keluar();
          await _rampung(t);
          dunia.masuk('uid-b');
          await _rampung(t);
          expect(dunia.penjaga.aktif, 0);
          expect(dunia.penjaga.dibuka, hasLength(1));
          c.dispose();
        });
      } else if (kasus.dilepas) {
        test('dilepas begitu tidak ada yang menonton (autoDispose): tidak ada pendengar yang tersisa', () async {
          final (dunia, c) = _siapkan(kasus);
          dunia.masuk('uid-a');
          final p = _pantau(c, kasus.provider());
          await tunggu();
          expect(dunia.penjaga.aktif, kasus.pendengar, reason: 'syarat tes: pendengar hidup selama ditonton');
          p.tutup();
          await tunggu();
          expect(dunia.penjaga.aktif, 0, reason: 'pendengar menumpuk walau layarnya sudah ditutup');
        });
      }
    });
  }

  group('detak 30 detik sesudah halaman tryout ditinggalkan (A-228)', () {
    late DateTime jam;

    ProviderContainer siapkan() {
      final dunia = DuniaAkun();
      addTearDown(dunia.tutup);
      jam = DateTime.utc(2027, 2, 6, 1, 55);
      dunia.fungsi.aturDengan(Kontrak.callableWaktuServer, (_) => {'sekarangMs': jam.millisecondsSinceEpoch});
      return ProviderContainer(overrides: [...dunia.overrides, jamPerangkatProvider.overrideWithValue(() => jam)]);
    }

    /// Majukan jam perangkat dan waktu tes bersama-sama.
    Future<void> maju(WidgetTester t, Duration d) async {
      jam = jam.add(d);
      await t.pump(d);
    }

    testWidgets('dibuka lagi: jamnya langsung yang sekarang, bukan dari kunjungan sebelumnya', (t) async {
      final c = siapkan();
      final pertama = _pantau(c, detakProvider);
      await _rampung(t);
      final awal = pertama.baca().value!;
      pertama.tutup();
      await maju(t, const Duration(minutes: 7));
      final kedua = _pantau(c, detakProvider);
      await _rampung(t);
      expect(kedua.baca().value!.difference(awal), const Duration(minutes: 7));
      await maju(t, const Duration(seconds: 30));
      expect(kedua.baca().value!.difference(awal), const Duration(minutes: 7, seconds: 30), reason: 'tetap berdetak');
      c.dispose();
    });

    testWidgets('halamannya tertutup halaman lain lalu terlihat lagi: sama', (t) async {
      final c = siapkan();
      final langganan = c.listen(detakProvider, (_, _) {});
      await _rampung(t);
      final awal = langganan.read().value!;
      langganan.pause();
      await maju(t, const Duration(minutes: 7));
      langganan.resume();
      await _rampung(t);
      expect(langganan.read().value!.difference(awal), const Duration(minutes: 7));
      c.dispose();
    });
  });

  group('keanggotaan dan konteks mengikuti akun', () {
    test('konteksSayaProvider: peserta A keluar, peserta B masuk di tab yang sama: program B terbaca', () async {
      final dunia = DuniaAkun();
      addTearDown(dunia.tutup);
      dunia.repo
        ..isiKeanggotaan('uid-a', keanggotaanPesertaContoh())
        ..isiKeanggotaan('uid-b', keanggotaanPesertaContoh())
        ..isiProgram(idProgramContoh, programContoh());
      final c = ProviderContainer(overrides: dunia.overrides);
      addTearDown(c.dispose);
      final baca = _pantau(c, konteksSayaProvider).baca;

      dunia.masuk('uid-a');
      await tunggu();
      expect(baca().value?.program?.judul, 'Bimbel UTBK Angkatan Contoh');

      dunia.keluar();
      await tunggu();
      dunia.masuk('uid-b');
      await tunggu();
      // Sebelum perbaikan: programBimbelProvider tetap AsyncError(permission-denied), jadi konteks menjadi "tanpa program" dan
      // beranda menampilkan "Program belum bisa dibuka" padahal programnya terbit.
      expect(baca().hasError, isFalse);
      expect(baca().value?.program, isNotNull, reason: 'program tidak terbaca ulang setelah akun berganti');
      expect(baca().value?.program?.judul, 'Bimbel UTBK Angkatan Contoh');
    });

    test('galat izin di luar siklus akun tetap diteruskan (bukan ditelan)', () async {
      final dunia = DuniaAkun();
      addTearDown(dunia.tutup);
      dunia.repo.gagal(KunciRepo.program(_pid), izinDitolakRules());
      final c = ProviderContainer(overrides: dunia.overrides);
      addTearDown(c.dispose);
      dunia.masuk('uid-a');
      final baca = _pantau(c, programBimbelProvider(_pid)).baca;
      await tunggu();
      expect(baca().hasError, isTrue);
      expect(GalatBimbel.dari(baca().error!).kode, 'permission-denied');
    });
  });
}
