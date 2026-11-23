import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/model_bank.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart';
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

/// Berlangganan supaya provider tetap hidup; kembalikan pembaca nilai terakhir dan penutup langganan.
({T Function() baca, void Function() tutup}) _pantau<T>(ProviderContainer c, ProviderListenable<T> provider) {
  final langganan = c.listen(provider, (_, _) {});
  addTearDown(langganan.close);
  return (baca: () => langganan.read(), tutup: langganan.close);
}

/// Satu provider data yang diuji: cara membacanya, cara mengisi sumbernya, dan apakah harus dilepas saat tak ditonton.
class _Kasus {
  _Kasus(this.nama, this.provider, this.isi, {this.dilepas = true});

  final String nama;
  final ProviderListenable<AsyncValue<Object?>> Function() provider;
  final void Function(DuniaAkun dunia) isi;

  /// `autoDispose`: pendengarnya harus dilepas begitu tidak ada yang menonton.
  final bool dilepas;
}

const _pid = 'p1';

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
  _Kasus(
    'bankSoalAntreanProvider (status)',
    () => bankSoalAntreanProvider(const SaringanBank(status: StatusBank.diajukan)),
    (d) => d.repo.isiBankSoalStatus(StatusBank.diajukan, [soalBankContoh()]),
  ),
  _Kasus(
    'bankSoalAntreanProvider (mapel dan status)',
    () => bankSoalAntreanProvider(const SaringanBank(status: StatusBank.diajukan, mapel: 'pk')),
    (d) => d.repo.isiBankSoalMapelStatus('pk', StatusBank.diajukan, [soalBankContoh()]),
  ),
  _Kasus('bankSoalAntreanProvider (mapel saja)', () => bankSoalAntreanProvider(const SaringanBank(mapel: 'pk')), (d) => d.repo.isiBankSoalSemua([soalBankContoh()])),
];

(DuniaAkun, ProviderContainer) _siapkan(_Kasus kasus) {
  final dunia = DuniaAkun();
  addTearDown(dunia.tutup);
  kasus.isi(dunia);
  final c = ProviderContainer(overrides: dunia.overrides);
  addTearDown(c.dispose);
  return (dunia, c);
}

void main() {
  for (final kasus in _semuaKasus()) {
    group(kasus.nama, () {
      test('tanpa akun: tidak ada pendengar yang dibuka (tidak ditolak rules) dan tetap memuat', () async {
        final (dunia, c) = _siapkan(kasus);
        final baca = _pantau(c, kasus.provider()).baca;
        await tunggu();
        expect(dunia.penjaga.dibuka, isEmpty, reason: 'pendengar tanpa akun ditolak rules dan mati selamanya');
        expect(baca().isLoading, isTrue);
        expect(baca().hasError, isFalse);
      });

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

      if (kasus.dilepas) {
        test('dilepas begitu tidak ada yang menonton (autoDispose): tidak ada pendengar yang tersisa', () async {
          final (dunia, c) = _siapkan(kasus);
          dunia.masuk('uid-a');
          final p = _pantau(c, kasus.provider());
          await tunggu();
          expect(dunia.penjaga.aktif, 1, reason: 'syarat tes: pendengar hidup selama ditonton');
          p.tutup();
          await tunggu();
          expect(dunia.penjaga.aktif, 0, reason: 'pendengar menumpuk walau layarnya sudah ditutup');
        });
      }
    });
  }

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
