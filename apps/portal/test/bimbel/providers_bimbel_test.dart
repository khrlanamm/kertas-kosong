import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart';
import 'package:portal/data/model.dart' show StatusPendaftar;
import 'package:portal/data/providers.dart' show authProvider;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';

import 'bantu/fake_fungsi_bimbel.dart';
import 'bantu/fake_repo_bimbel.dart';
import 'bantu/fixture_bimbel.dart';

/// Beri kesempatan stream dan provider turunan memproses peristiwa.
Future<void> tunggu() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

ProviderContainer buat(FakeRepoBimbel repo, {String? uid, FakeFungsiBimbel? fungsi}) {
  addTearDown(repo.tutup);
  final c = ProviderContainer(overrides: overrideBimbel(repo: repo, fungsi: fungsi ?? FakeFungsiBimbel(), uid: uid));
  addTearDown(c.dispose);
  return c;
}

/// Berlangganan supaya provider tetap hidup, lalu kembalikan pembaca nilai terakhir.
T Function() pantau<T>(ProviderContainer c, ProviderListenable<T> provider) {
  final langganan = c.listen(provider, (_, _) {});
  addTearDown(langganan.close);
  return () => langganan.read();
}

FirebaseException izinDitolak() => FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied', message: 'Missing or insufficient permissions.');

void main() {
  const pid = idProgramContoh;
  const uidPeserta = uidPesertaContoh;

  group('uidAktifProvider', () {
    test('null selama status login belum diketahui, uid setelah masuk, null lagi setelah keluar', () async {
      final repo = FakeRepoBimbel();
      final auth = StreamController<User?>.broadcast();
      addTearDown(auth.close);
      final c = ProviderContainer(overrides: [repoBimbelProvider.overrideWithValue(repo), authProvider.overrideWith((ref) => auth.stream)]);
      addTearDown(c.dispose);
      final baca = pantau(c, uidAktifProvider);
      await tunggu();
      expect(baca(), isNull, reason: 'login belum diketahui');
      auth.add(UserPalsu(uidPeserta));
      await tunggu();
      expect(baca(), uidPeserta);
      auth.add(null);
      await tunggu();
      expect(baca(), isNull);
    });

    test('tidak berubah saat aliran login mengeluarkan akun yang sama lagi (data tidak dibaca ulang tanpa perlu)', () async {
      final repo = FakeRepoBimbel();
      final auth = StreamController<User?>.broadcast();
      addTearDown(auth.close);
      final c = ProviderContainer(overrides: [repoBimbelProvider.overrideWithValue(repo), authProvider.overrideWith((ref) => auth.stream)]);
      addTearDown(c.dispose);
      var berubah = 0;
      final langganan = c.listen(uidAktifProvider, (_, _) => berubah++);
      addTearDown(langganan.close);
      auth.add(UserPalsu(uidPeserta));
      await tunggu();
      expect(berubah, 1);
      auth.add(UserPalsu(uidPeserta));
      await tunggu();
      expect(berubah, 1);
    });
  });

  group('keanggotaanSayaProvider', () {
    test('tetap memuat selama status login belum diketahui', () async {
      final repo = FakeRepoBimbel();
      final belumAda = Completer<User?>();
      final c = ProviderContainer(
        overrides: [repoBimbelProvider.overrideWithValue(repo), authProvider.overrideWith((ref) => belumAda.future.asStream())],
      );
      addTearDown(c.dispose);
      final baca = pantau(c, keanggotaanSayaProvider);
      await tunggu();
      expect(baca().isLoading, isTrue);
      belumAda.complete(UserPalsu(uidPeserta));
      repo.isiKeanggotaan(uidPeserta, keanggotaanPesertaContoh());
      await tunggu();
      expect(baca().value?.uid, uidPeserta);
    });

    test('tanpa akun: null tanpa membaca repo', () async {
      final repo = FakeRepoBimbel();
      final c = buat(repo, uid: null);
      final baca = pantau(c, keanggotaanSayaProvider);
      await tunggu();
      expect(baca().hasValue, isTrue);
      expect(baca().value, isNull);
    });

    test('mengikuti dokumen keanggotaan milik akun yang masuk', () async {
      final repo = FakeRepoBimbel()..isiKeanggotaan(uidPeserta, keanggotaanPesertaContoh())..isiKeanggotaan('orang-lain', keanggotaanTentorContoh());
      final c = buat(repo, uid: uidPeserta);
      final baca = pantau(c, keanggotaanSayaProvider);
      await tunggu();
      expect(baca().value?.peran, PeranProgram.peserta);
      expect(baca().value?.kelas, 'A');

      repo.isiKeanggotaan(uidPeserta, null);
      await tunggu();
      expect(baca().value, isNull);
    });

    test('galat repo diteruskan dan tidak diulang otomatis', () async {
      final repo = FakeRepoBimbel()..gagal(KunciRepo.keanggotaan(uidPeserta), izinDitolak());
      final c = buat(repo, uid: uidPeserta);
      final baca = pantau(c, keanggotaanSayaProvider);
      await tunggu();
      expect(baca().hasError, isTrue);
      final galat = GalatBimbel.dari(baca().error!);
      expect(galat.kode, 'permission-denied');
      await Future<void>.delayed(const Duration(seconds: 2));
      expect(baca().hasError, isTrue, reason: 'tanpa retry otomatis; layar yang memutuskan');
    });
  });

  group('konteksSayaProvider', () {
    test('null bila tidak punya keanggotaan', () async {
      final repo = FakeRepoBimbel()..isiKeanggotaan(uidPeserta, null);
      final c = buat(repo, uid: uidPeserta);
      final baca = pantau(c, konteksSayaProvider);
      await tunggu();
      expect(baca().hasValue, isTrue);
      expect(baca().value, isNull);
      expect(c.read(kelasSayaProvider), isNull);
      expect(c.read(peranSayaProvider), isNull);
      expect(c.read(slotSayaProvider).value, isEmpty);
    });

    test('null untuk akun yang belum masuk', () async {
      final c = buat(FakeRepoBimbel(), uid: null);
      final baca = pantau(c, konteksSayaProvider);
      await tunggu();
      expect(baca().value, isNull);
    });

    test('memuat selama keanggotaan atau program belum tiba', () async {
      final repo = FakeRepoBimbel();
      final c = buat(repo, uid: uidPeserta);
      final baca = pantau(c, konteksSayaProvider);
      await tunggu();
      expect(baca().isLoading, isTrue, reason: 'keanggotaan belum diisi');

      repo.isiKeanggotaan(uidPeserta, keanggotaanPesertaContoh());
      await tunggu();
      expect(baca().isLoading, isTrue, reason: 'program belum diisi');

      repo.isiProgram(pid, programContoh());
      await tunggu();
      expect(baca().hasValue, isTrue);
    });

    test('terisi: keanggotaan dan program', () async {
      final repo = FakeRepoBimbel()
        ..isiKeanggotaan(uidPeserta, keanggotaanPesertaContoh())
        ..isiProgram(pid, programContoh());
      final c = buat(repo, uid: uidPeserta);
      final baca = pantau(c, konteksSayaProvider);
      await tunggu();
      final k = baca().value!;
      expect(k.keanggotaan.uid, uidPeserta);
      expect(k.programId, pid);
      expect(k.program?.judul, 'Bimbel UTBK Angkatan Contoh');
      expect(k.peran, PeranProgram.peserta);
      expect(k.kelas, 'A');
      expect(k.diterima, isTrue);
      expect(k.stafDiterima, isFalse);
      expect(c.read(kelasSayaProvider), 'A');
      expect(c.read(peranSayaProvider), PeranProgram.peserta);
    });

    test('program yang dihapus (null) tetap menghasilkan konteks tanpa program', () async {
      final repo = FakeRepoBimbel()
        ..isiKeanggotaan(uidPeserta, keanggotaanPesertaContoh())
        ..isiProgram(pid, null);
      final c = buat(repo, uid: uidPeserta);
      final baca = pantau(c, konteksSayaProvider);
      await tunggu();
      expect(baca().value?.program, isNull);
      expect(baca().value?.keanggotaan.programId, pid);
    });

    test('program ditolak rules (draf atau sedang dihapus) menjadi konteks tanpa program', () async {
      final repo = FakeRepoBimbel()
        ..isiKeanggotaan(uidPeserta, keanggotaanPesertaContoh())
        ..gagal(KunciRepo.program(pid), izinDitolak());
      final c = buat(repo, uid: uidPeserta);
      final baca = pantau(c, konteksSayaProvider);
      await tunggu();
      expect(baca().hasError, isFalse);
      expect(baca().value, isNotNull);
      expect(baca().value!.program, isNull);
    });

    test('galat jaringan membaca program diteruskan sebagai galat', () async {
      final repo = FakeRepoBimbel()
        ..isiKeanggotaan(uidPeserta, keanggotaanPesertaContoh())
        ..gagal(KunciRepo.program(pid), FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'));
      final c = buat(repo, uid: uidPeserta);
      final baca = pantau(c, konteksSayaProvider);
      await tunggu();
      expect(baca().hasError, isTrue);
      expect(GalatBimbel.dari(baca().error!).pesan, GalatBimbel.pesanTakTerjangkau);
    });

    test('galat membaca keanggotaan diteruskan', () async {
      final repo = FakeRepoBimbel()..gagal(KunciRepo.keanggotaan(uidPeserta), izinDitolak());
      final c = buat(repo, uid: uidPeserta);
      final baca = pantau(c, konteksSayaProvider);
      await tunggu();
      expect(baca().hasError, isTrue);
    });

    test('perubahan program mengalir ke konteks', () async {
      final repo = FakeRepoBimbel()
        ..isiKeanggotaan(uidPeserta, keanggotaanPesertaContoh())
        ..isiProgram(pid, programContoh());
      final c = buat(repo, uid: uidPeserta);
      final baca = pantau(c, konteksSayaProvider);
      await tunggu();
      expect(baca().value?.program?.judul, 'Bimbel UTBK Angkatan Contoh');

      repo.isiProgram(pid, ProgramBimbel(id: pid, judul: 'Judul Baru'));
      await tunggu();
      expect(baca().value?.program?.judul, 'Judul Baru');
    });

    test('peserta menunggu belum dibagi kelas: kelas null, belum diterima', () async {
      final repo = FakeRepoBimbel()
        ..isiKeanggotaan(uidPeserta, keanggotaanContoh(nama: 'peserta menunggu belum berkelas'))
        ..isiProgram(pid, programContoh());
      final c = buat(repo, uid: uidPeserta);
      final baca = pantau(c, konteksSayaProvider);
      await tunggu();
      expect(baca().value?.keanggotaan.status, StatusPendaftar.menunggu);
      expect(baca().value?.diterima, isFalse);
      expect(c.read(kelasSayaProvider), isNull);
    });
  });

  group('slotSayaProvider', () {
    final slotA = Slot(id: 'A_pk', kelas: 'A', mapel: 'pk', tentor: const [Orang(uid: uidTentorContoh, nama: 'Budi Contoh')], tentorUid: const [uidTentorContoh]);
    final slotB = Slot(id: 'B_pm', kelas: 'B', mapel: 'pm', fasilitator: const [Orang(uid: uidTentorContoh, nama: 'Budi Contoh')], fasilitatorUid: const [uidTentorContoh]);
    final slotLain = Slot(id: 'A_pu', kelas: 'A', mapel: 'pu', tentor: const [Orang(uid: 'orang-lain', nama: 'Sari')], tentorUid: const ['orang-lain']);

    test('staf diterima: hanya slot yang memuat uid saya (tentor atau fasilitator)', () async {
      final repo = FakeRepoBimbel()
        ..isiKeanggotaan(uidTentorContoh, keanggotaanTentorContoh())
        ..isiProgram(pid, programContoh())
        ..isiSlot(pid, [slotLain, slotA, slotB]);
      final c = buat(repo, uid: uidTentorContoh);
      final baca = pantau(c, slotSayaProvider);
      await tunggu();
      expect(baca().value?.map((s) => s.id), ['A_pk', 'B_pm']);
      expect(c.read(peranSayaProvider), PeranProgram.tentor);
    });

    test('memuat selama slot belum tiba', () async {
      final repo = FakeRepoBimbel()
        ..isiKeanggotaan(uidTentorContoh, keanggotaanTentorContoh())
        ..isiProgram(pid, programContoh());
      final c = buat(repo, uid: uidTentorContoh);
      final baca = pantau(c, slotSayaProvider);
      await tunggu();
      expect(baca().isLoading, isTrue);
      repo.isiSlot(pid, [slotA]);
      await tunggu();
      expect(baca().value?.map((s) => s.id), ['A_pk']);
    });

    test('slot kosong menghasilkan daftar kosong', () async {
      final repo = FakeRepoBimbel()
        ..isiKeanggotaan(uidTentorContoh, keanggotaanTentorContoh())
        ..isiProgram(pid, programContoh())
        ..isiSlot(pid, [slotLain]);
      final c = buat(repo, uid: uidTentorContoh);
      final baca = pantau(c, slotSayaProvider);
      await tunggu();
      expect(baca().value, isEmpty);
    });

    test('peserta mendapat daftar kosong tanpa membaca slot', () async {
      final repo = FakeRepoBimbel()
        ..isiKeanggotaan(uidPeserta, keanggotaanPesertaContoh())
        ..isiProgram(pid, programContoh())
        ..isiSlot(pid, [slotA]);
      final c = buat(repo, uid: uidPeserta);
      final baca = pantau(c, slotSayaProvider);
      await tunggu();
      expect(baca().value, isEmpty);
    });

    test('staf yang masih menunggu belum mendapat slot', () async {
      final repo = FakeRepoBimbel()
        ..isiKeanggotaan(uidFasilitatorContoh, keanggotaanContoh(nama: 'fasilitator menunggu tanpa mapel'))
        ..isiProgram(pid, programContoh())
        ..isiSlot(pid, [Slot(id: 'A_pk', kelas: 'A', mapel: 'pk', fasilitator: const [Orang(uid: uidFasilitatorContoh)], fasilitatorUid: const [uidFasilitatorContoh])]);
      final c = buat(repo, uid: uidFasilitatorContoh);
      final baca = pantau(c, slotSayaProvider);
      await tunggu();
      expect(baca().value, isEmpty);
      expect(c.read(konteksSayaProvider).value?.stafDiterima, isFalse);
    });

    test('slot berubah mengalir', () async {
      final repo = FakeRepoBimbel()
        ..isiKeanggotaan(uidTentorContoh, keanggotaanTentorContoh())
        ..isiProgram(pid, programContoh())
        ..isiSlot(pid, [slotA]);
      final c = buat(repo, uid: uidTentorContoh);
      final baca = pantau(c, slotSayaProvider);
      await tunggu();
      expect(baca().value, hasLength(1));
      repo.isiSlot(pid, [slotA, slotB]);
      await tunggu();
      expect(baca().value, hasLength(2));
    });

    test('tanpa keanggotaan: kosong', () async {
      final repo = FakeRepoBimbel()..isiKeanggotaan(uidPeserta, null);
      final c = buat(repo, uid: uidPeserta);
      final baca = pantau(c, slotSayaProvider);
      await tunggu();
      expect(baca().value, isEmpty);
    });
  });

  group('provider daftar dan keluarga', () {
    test('programTerbitBimbelProvider dan programAdminProvider', () async {
      final repo = FakeRepoBimbel()
        ..isiProgramTerbit([programContoh()])
        ..isiProgramAdmin([programContoh(), programContoh(nama: 'bimbel draf kosong')]);
      final c = buat(repo, uid: uidAdminContoh);
      final terbit = pantau(c, programTerbitBimbelProvider);
      final admin = pantau(c, programAdminProvider);
      await tunggu();
      expect(terbit().value, hasLength(1));
      expect(admin().value, hasLength(2));
    });

    test('programAdminProvider: terbaru dulu, walau server mengirimnya menurut id', () async {
      final repo = FakeRepoBimbel()
        ..isiProgramAdmin([
          ProgramBimbel(id: 'a', judul: 'Lama', dibuat: DateTime.utc(2025)),
          ProgramBimbel(id: 'b', judul: 'Tanpa tanggal'),
          ProgramBimbel(id: 'c', judul: 'Baru', dibuat: DateTime.utc(2027)),
        ]);
      final baca = pantau(buat(repo, uid: uidAdminContoh), programAdminProvider);
      await tunggu();
      expect([for (final p in baca().value!) p.id], ['c', 'a', 'b']);
    });

    test('programBimbelProvider(pid) memisahkan program per id', () async {
      final repo = FakeRepoBimbel()
        ..isiProgram('p1', ProgramBimbel(id: 'p1', judul: 'Satu'))
        ..isiProgram('p2', ProgramBimbel(id: 'p2', judul: 'Dua'));
      // Provider data per-akun tidak membuka pendengar tanpa akun (rules menolaknya), jadi tes ini butuh akun yang masuk.
      final c = buat(repo, uid: uidPesertaContoh);
      final satu = pantau(c, programBimbelProvider('p1'));
      final dua = pantau(c, programBimbelProvider('p2'));
      await tunggu();
      expect(satu().value?.judul, 'Satu');
      expect(dua().value?.judul, 'Dua');
    });

    test('pendaftar, slot, pertemuan, dan meet per program', () async {
      final repo = FakeRepoBimbel()
        ..isiPendaftarProgram(pid, [pendaftarContoh()])
        ..isiSlot(pid, [slotContoh()])
        ..isiPertemuan(pid, [pertemuanContoh()])
        ..isiMeet(pid, [meetContoh()]);
      final c = buat(repo, uid: uidAdminContoh);
      final pendaftar = pantau(c, pendaftarProgramProvider(pid));
      final slot = pantau(c, slotProgramProvider(pid));
      final pertemuan = pantau(c, pertemuanProgramProvider(pid));
      final meet = pantau(c, meetProgramProvider(pid));
      final lain = pantau(c, slotProgramProvider('lain'));
      await tunggu();
      expect(pendaftar().value?.single.uid, uidPeserta1Contoh);
      expect(slot().value?.single.id, 'A_pk');
      expect(pertemuan().value?.single.id, 'A_pu_1');
      expect(meet().value?.single.tautan, startsWith('https://meet.google.com/'));
      expect(lain().isLoading, isTrue, reason: 'program lain belum diisi');
    });

    test('galat stream keluarga diteruskan tanpa mengulang otomatis', () async {
      final repo = FakeRepoBimbel()..gagal(KunciRepo.pendaftarProgram(pid), izinDitolak());
      final c = buat(repo, uid: uidPeserta);
      final baca = pantau(c, pendaftarProgramProvider(pid));
      await tunggu();
      expect(baca().hasError, isTrue);
      expect(GalatBimbel.dari(baca().error!).kode, 'permission-denied');
    });

    test('fungsiBimbelProvider dan repoBimbelProvider dapat di-override', () {
      final fungsi = FakeFungsiBimbel();
      final repo = FakeRepoBimbel();
      final c = ProviderContainer(overrides: [fungsiBimbelProvider.overrideWithValue(fungsi), repoBimbelProvider.overrideWithValue(repo)]);
      addTearDown(c.dispose);
      expect(identical(c.read(fungsiBimbelProvider), fungsi), isTrue);
      expect(identical(c.read(repoBimbelProvider), repo), isTrue);
    });
  });

  group('FakeRepoBimbel', () {
    test('pendengar baru langsung menerima nilai terakhir, dan stream memuat selama belum diisi', () async {
      final repo = FakeRepoBimbel();
      addTearDown(repo.tutup);
      final nilai = <int>[];
      final sub = repo.pantauSlot('p').listen((d) => nilai.add(d.length));
      await tunggu();
      expect(nilai, isEmpty, reason: 'belum diisi = memuat');
      repo.isiSlot('p', [slotContoh()]);
      await tunggu();
      expect(nilai, [1]);
      final nilai2 = <int>[];
      final sub2 = repo.pantauSlot('p').listen((d) => nilai2.add(d.length));
      await tunggu();
      expect(nilai2, [1], reason: 'pendengar baru menerima nilai terakhir');
      repo.isiSlot('p', [slotContoh(), slotContoh()]);
      await tunggu();
      expect(nilai, [1, 2]);
      expect(nilai2, [1, 2]);
      await sub.cancel();
      await sub2.cancel();
    });

    test('ambil... mengembalikan nilai, galat, atau bawaan kosong', () async {
      final repo = FakeRepoBimbel();
      addTearDown(repo.tutup);
      expect(await repo.ambilPeringkat(pid), isEmpty);
      repo.isiPeringkat(pid, [skorContoh()]);
      repo.isiPeringkat(pid, [skorContoh(), skorContoh()], kelas: 'A');
      expect(await repo.ambilPeringkat(pid), hasLength(1));
      expect(await repo.ambilPeringkat(pid, kelas: 'A'), hasLength(2));
      repo.gagal(KunciRepo.peringkat(pid), izinDitolak());
      await expectLater(repo.ambilPeringkat(pid), throwsA(isA<FirebaseException>()));
    });

    test('tulis catatan tercatat atau gagal sesuai program', () async {
      final repo = FakeRepoBimbel();
      await repo.tulisCatatanAdmin(pid, uidPeserta, 'Berkas lengkap.');
      await repo.tulisCatatanInternal(pid, uidPeserta, 'Hubungi wali.');
      expect(repo.catatanAdminDitulis.single, (pid: pid, uid: uidPeserta, teks: 'Berkas lengkap.'));
      expect(repo.catatanInternalDitulis.single.teks, 'Hubungi wali.');
      repo.galatTulis = const GalatBimbel(kode: 'permission-denied', pesan: 'Tidak boleh.');
      await expectLater(repo.tulisCatatanAdmin(pid, uidPeserta, 'x'), throwsA(isA<GalatBimbel>()));
    });
  });

  group('fixture bimbel', () {
    test('semua fungsi contoh membaca berkas bersama tanpa melempar', () {
      expect(programContoh().judul, 'Bimbel UTBK Angkatan Contoh');
      expect(programContoh().fase, hasLength(3));
      expect(programContoh().mapel, hasLength(7));
      expect(pendaftarContoh().peran, PeranProgram.peserta);
      expect(keanggotaanPesertaContoh().kelas, 'A');
      expect(keanggotaanTentorContoh().mapel, ['pk', 'pm']);
      expect(slotContoh().tentorUid, [uidTentorContoh]);
      expect(pertemuanContoh().id, 'A_pu_1');
      expect(pertemuanContoh(nama: 'terjadwal dua jam').mulai, isNotNull);
      expect(meetContoh().ada, isTrue);
      expect(materiContoh().nomor, 1);
      expect(absenContoh().uid, uidPeserta);
      expect(skorContoh().poin, 25);
      expect(koreksiContoh().delta, isNonZero);
      expect(abstrakContoh().pertemuanId, 'A_pu_1');
      expect(soalBankContoh().mapel, 'pk');
      expect(catatanInternalContoh().teks, isNotEmpty);
    });

    test('Timestamp palsu dari {"_t"} menjadi DateTime', () {
      final p = programContoh();
      expect(p.dibuat, isNotNull);
      expect(p.dibuat!.toUtc(), DateTime.utc(2027, 1, 2, 3));
      expect(hidrasi({'_t': '2027-01-02T03:00:00Z'}), isA<Timestamp>());
    });

    test('nama kasus yang tidak ada memberi pesan yang menunjukkan pilihan', () {
      expect(() => programContoh(nama: 'tidak ada'), throwsA(isA<StateError>().having((e) => e.message, 'pesan', contains('bimbel lengkap'))));
    });
  });
}
