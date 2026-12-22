import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_anggota.dart' show Slot;
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart';
import 'package:portal/halaman/bimbel/admin/langkah_jadwal.dart';
import 'package:portal/halaman/bimbel/bersama/halaman_jadwal.dart';
import 'package:portal/halaman/bimbel/bersama/halaman_pertemuan.dart';
import 'package:portal/halaman/bimbel/fasilitator/beranda_fasilitator.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';

import 'bantu/fake_fungsi_bimbel.dart';
import 'bantu/fake_repo_bimbel.dart';
import 'bantu/fixture_bimbel.dart';
import 'bersama/bantu_bersama.dart' as bersama;
import 'bersama/bantu_galat.dart';
import 'daftar/bantu_daftar.dart' as daftar;
import 'fasilitator/bantu_fasilitator.dart' as fasil;
import 'peserta/bantu_peserta.dart' as peserta;

// Temuan 12: layar yang membaca stream lewat `.value` menelan galat. Karena `retry` dimatikan, satu galat sementara
// (unavailable, permission-denied sesaat sesudah login) mematikan pendengar selamanya, dan "tidak ada Meet/slot/anggota" tampil
// permanen tanpa tombol "Coba lagi". Tiap tes di sini: sumber gagal, layar membedakan galat dari kosong dan menawarkan
// "Coba lagi", tombolnya membuka langganan BARU ke sumber (bukan menghitung ulang provider turunan), lalu data tampil.

const String _pid = idProgramContoh;

FirebaseException _tidakTerjangkau() => FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');

/// 12.20 WIB pada 15 Maret 2027: A_pu_2 (12.30 sampai 14.00\u00a0WIB) sudah dalam jendela Meet.
final DateTime _jendelaMeet = DateTime.utc(2027, 3, 15, 5, 20);

const Meet _meetA = Meet(id: 'A_pu_2', tautan: bersama.tautanMeet);

Finder _coba() => find.text('Coba lagi');

Future<void> _ketuk(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f.first);
  await tester.pump();
  await tester.tap(f.first);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(bersama.siapkanLokal);

  group('halaman pertemuan', () {
    Future<void> pasang(WidgetTester tester, RepoHitung repo, {required PeranProgram peran, void Function(RepoHitung)? gagal, List<Slot>? slot}) => bersama.pasangPertemuan(
      tester,
      (pid, id) => HalamanPertemuan(programId: pid, pertemuanId: id),
      pertemuanId: 'A_pu_2',
      anggota: bersama.anggotaUji(peran),
      slot: slot,
      repoLain: repo,
      sekarang: _jendelaMeet,
      siapkan: (r) {
        bersama.isiDasarPertemuan('A_pu_2')(r);
        gagal?.call(r as RepoHitung);
      },
    );

    testWidgets('galat membaca Meet: bukan "belum diisi", ada Coba lagi yang membuka langganan baru', (tester) async {
      final repo = RepoHitung();
      await pasang(tester, repo, peran: PeranProgram.peserta, gagal: (r) => r.gagal(KunciRepo.meetPertemuan(_pid, 'A_pu_2'), _tidakTerjangkau()));
      expect(find.text('Tautan Meet belum diisi'), findsNothing, reason: 'galat tidak boleh tampak seperti tautan yang belum diisi fasilitator');
      expect(find.text('Buka Google Meet'), findsNothing);
      expect(find.text('Tautan Meet belum bisa dimuat.'), findsOneWidget);
      expect(_coba(), findsOneWidget);
      expect(repo.hitung(KunciRepo.meetPertemuan(_pid, 'A_pu_2')), 1);

      await _ketuk(tester, _coba());
      expect(repo.hitung(KunciRepo.meetPertemuan(_pid, 'A_pu_2')), 2, reason: 'Coba lagi harus membuka langganan baru ke sumber');

      repo.isiMeetPertemuan(_pid, 'A_pu_2', _meetA);
      await tester.pumpAndSettle();
      expect(find.text('Buka Google Meet'), findsOneWidget);
      expect(find.text('Tautan Meet belum bisa dimuat.'), findsNothing);
    });

    testWidgets('galat membaca slot bagi fasilitator: pesan, Coba lagi, lalu tombol layar QR muncul', (tester) async {
      final repo = RepoHitung();
      final slot = [bersama.slotUji('A', 'pu', fasilitator: [uidPesertaContoh])];
      await pasang(tester, repo, peran: PeranProgram.fasilitator, slot: slot, gagal: (r) => r.gagal(KunciRepo.slot(_pid), _tidakTerjangkau()));
      expect(find.text('Buka layar QR absen'), findsNothing);
      expect(find.textContaining('Daftar slot belum bisa dimuat'), findsOneWidget, reason: 'tombol QR hilang tanpa kabar');
      expect(_coba(), findsOneWidget);
      final awal = repo.hitung(KunciRepo.slot(_pid));

      await _ketuk(tester, _coba());
      expect(repo.hitung(KunciRepo.slot(_pid)), greaterThan(awal), reason: 'Coba lagi harus membuka langganan baru ke sumber');

      repo.isiSlot(_pid, slot);
      await tester.pumpAndSettle();
      expect(find.text('Buka layar QR absen'), findsOneWidget);
      expect(find.textContaining('Daftar slot belum bisa dimuat'), findsNothing);
    });

    testWidgets('galat membaca keanggotaan: layar menampilkan galat dengan Coba lagi, bukan menganggap bukan anggota', (tester) async {
      final repo = RepoHitung();
      await pasang(tester, repo, peran: PeranProgram.peserta, gagal: (r) => r.gagal(KunciRepo.keanggotaan(uidPesertaContoh), _tidakTerjangkau()));
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      expect(_coba(), findsOneWidget);
      expect(find.text('Buka Google Meet'), findsNothing);
      expect(find.text('Tautan Meet belum diisi'), findsNothing);
      final awal = repo.hitung(KunciRepo.keanggotaan(uidPesertaContoh));

      await _ketuk(tester, _coba());
      expect(repo.hitung(KunciRepo.keanggotaan(uidPesertaContoh)), greaterThan(awal), reason: 'Coba lagi harus membaca ulang keanggotaan');

      repo.isiKeanggotaan(uidPesertaContoh, bersama.anggotaUji(PeranProgram.peserta));
      repo.isiMeetPertemuan(_pid, 'A_pu_2', _meetA);
      await tester.pumpAndSettle();
      expect(find.text('Buka Google Meet'), findsOneWidget);
    });
  });

  group('jadwal', () {
    Future<void> pasang(WidgetTester tester, RepoHitung repo, {required PeranProgram peran, List<Meet>? meet, List<Slot>? slot, void Function(RepoHitung)? gagal}) => bersama.pasangHalaman(
      tester,
      const HalamanJadwalProgram(),
      anggota: bersama.anggotaUji(peran),
      pertemuan: bersama.pertemuanLengkap(),
      meet: meet ?? const [],
      slot: slot ?? const [],
      repoLain: repo,
      sekarang: _jendelaMeet,
      siapkan: (r) => gagal?.call(r as RepoHitung),
    );

    testWidgets('galat membaca daftar Meet: satu pesan dengan Coba lagi, tanpa "belum diisi" di tiap baris', (tester) async {
      final repo = RepoHitung();
      await pasang(tester, repo, peran: PeranProgram.peserta, gagal: (r) => r.gagal(KunciRepo.meet(_pid), _tidakTerjangkau()));
      expect(find.text('Tautan Meet belum bisa dimuat.'), findsOneWidget);
      expect(_coba(), findsOneWidget);
      expect(find.text('Tautan Meet belum diisi'), findsNothing, reason: 'tiap baris menyatakan tautan belum diisi padahal hanya gagal dimuat');
      expect(find.text('Buka Google Meet'), findsNothing);
      expect(repo.hitung(KunciRepo.meet(_pid)), 1);

      await _ketuk(tester, _coba());
      expect(repo.hitung(KunciRepo.meet(_pid)), 2, reason: 'Coba lagi harus membuka langganan baru ke sumber');

      repo.isiMeet(_pid, [_meetA]);
      await tester.pumpAndSettle();
      expect(find.text('Buka Google Meet'), findsOneWidget);
      expect(find.text('Tautan Meet belum bisa dimuat.'), findsNothing);
    });

    testWidgets('galat membaca slot staf: penanda kelas yang diampu tidak hilang tanpa kabar', (tester) async {
      final repo = RepoHitung();
      final slot = [bersama.slotUji('A', 'pu', tentor: [uidPesertaContoh])];
      await pasang(tester, repo, peran: PeranProgram.tentor, slot: slot, gagal: (r) => r.gagal(KunciRepo.slot(_pid), _tidakTerjangkau()));
      expect(find.text('Kelas yang kamu ampu'), findsNothing);
      expect(find.textContaining('Daftar slot belum bisa dimuat'), findsOneWidget);
      expect(_coba(), findsOneWidget);
      final awal = repo.hitung(KunciRepo.slot(_pid));

      await _ketuk(tester, _coba());
      expect(repo.hitung(KunciRepo.slot(_pid)), greaterThan(awal));

      repo.isiSlot(_pid, slot);
      await tester.pumpAndSettle();
      expect(find.text('Kelas yang kamu ampu'), findsWidgets);
      expect(find.textContaining('Daftar slot belum bisa dimuat'), findsNothing);
    });
  });

  group('halaman pendaftaran', () {
    testWidgets('HalamanProgram: galat membaca status pendaftaran diberi tahu, bukan dianggap belum mendaftar', (tester) async {
      final repo = RepoHitung()
        ..isiProgram(_pid, daftar.programDaftar())
        ..gagal(KunciRepo.pendaftarSaya(_pid, uidPesertaContoh), _tidakTerjangkau());
      await daftar.pasangDaftar(tester, lokasi: '/program/$_pid', repo: repo);
      expect(find.text('Status pendaftaranmu belum bisa dimuat.'), findsOneWidget);
      expect(_coba(), findsOneWidget);
      expect(repo.hitung(KunciRepo.pendaftarSaya(_pid, uidPesertaContoh)), 1);

      await _ketuk(tester, _coba());
      expect(repo.hitung(KunciRepo.pendaftarSaya(_pid, uidPesertaContoh)), 2, reason: 'Coba lagi harus membuka langganan baru ke sumber');

      repo.isiPendaftarSaya(_pid, uidPesertaContoh, null);
      await tester.pumpAndSettle();
      expect(find.text('Status pendaftaranmu belum bisa dimuat.'), findsNothing);
      expect(_coba(), findsNothing);
    });

    testWidgets('HalamanDaftar: galat membaca status pendaftaran diberi tahu pada kartu program', (tester) async {
      final program = daftar.programDaftar();
      final repo = RepoHitung()
        ..isiProgramTerbit([program])
        ..gagal(KunciRepo.pendaftarSaya(program.id, uidPesertaContoh), _tidakTerjangkau());
      await daftar.pasangDaftar(tester, repo: repo);
      expect(find.text('Status pendaftaranmu belum bisa dimuat.'), findsOneWidget);
      expect(_coba(), findsOneWidget);

      await _ketuk(tester, _coba());
      expect(repo.hitung(KunciRepo.pendaftarSaya(program.id, uidPesertaContoh)), 2, reason: 'Coba lagi harus membuka langganan baru ke sumber');

      repo.isiPendaftarSaya(program.id, uidPesertaContoh, null);
      await tester.pumpAndSettle();
      expect(find.text('Status pendaftaranmu belum bisa dimuat.'), findsNothing);
    });
  });

  group('beranda peserta', () {
    testWidgets('galat membaca daftar Meet: bukan "belum dipasang fasilitator", ada Coba lagi yang membuka langganan baru', (tester) async {
      final repo = RepoHitung();
      peserta.isiBeranda(repo);
      repo.gagal(KunciRepo.meet(_pid), _tidakTerjangkau());
      // 09.30 WIB: A_pu_1 (09.00 sampai 10.30\u00a0WIB) sedang berlangsung, jadi Meet seharusnya aktif.
      await peserta.pasangBeranda(tester, repo: repo, sekarang: DateTime.utc(2027, 3, 2, 2, 30));
      expect(find.text('Tautan Meet belum bisa dimuat.'), findsOneWidget);
      expect(find.text('Tautan belum dipasang fasilitator'), findsNothing);
      expect(_coba(), findsOneWidget);
      expect(repo.hitung(KunciRepo.meet(_pid)), 1);

      await _ketuk(tester, _coba());
      expect(repo.hitung(KunciRepo.meet(_pid)), 2, reason: 'Coba lagi harus membuka langganan baru ke sumber');

      repo.isiMeet(_pid, const [Meet(id: 'A_pu_1', tautan: peserta.meetA)]);
      await tester.pumpAndSettle();
      expect(find.text('Tautan Meet belum bisa dimuat.'), findsNothing);
      expect(tester.widget<ButtonStyleButton>(find.ancestor(of: find.text('Buka Google Meet'), matching: find.bySubtype<ButtonStyleButton>()).first).onPressed, isNotNull);
    });
  });

  group('beranda fasilitator', () {
    testWidgets('galat membaca Meet: pesan dengan Coba lagi yang membuka langganan baru', (tester) async {
      final jam = fasil.JamUji(fasil.mulaiUji.add(const Duration(minutes: 10)));
      addTearDown(jam.tutup);
      final repo = RepoHitung()
        ..isiProgram(_pid, programContoh())
        ..isiSlot(_pid, [fasil.buatSlot()])
        ..isiPertemuan(_pid, [fasil.buatPertemuan()])
        ..isiKeanggotaan(uidFasilitatorContoh, fasil.keanggotaanFasilitator())
        ..isiAbsenPertemuan(_pid, 'A_pu_1', const [])
        ..isiAbstrakPertemuan(_pid, 'A_pu_1', const [])
        ..gagal(KunciRepo.meet(_pid), _tidakTerjangkau());
      addTearDown(repo.tutup);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [...overrideBimbel(repo: repo, fungsi: FakeFungsiBimbel(), uid: uidFasilitatorContoh), ...jam.override],
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => ref.watch(konteksSayaProvider).when(
                  loading: () => const Text('Memuat konteks'),
                  error: (e, _) => Text('Galat $e'),
                  data: (k) => BerandaFasilitator(konteks: k!),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Tautan Meet belum bisa dimuat'), findsOneWidget);
      expect(_coba(), findsOneWidget);
      expect(repo.hitung(KunciRepo.meet(_pid)), 1);

      await _ketuk(tester, _coba());
      expect(repo.hitung(KunciRepo.meet(_pid)), 2, reason: 'Coba lagi harus membuka langganan baru ke sumber');

      repo.isiMeet(_pid, const []);
      await tester.pumpAndSettle();
      expect(find.textContaining('Tautan Meet belum bisa dimuat'), findsNothing);
      expect(_coba(), findsNothing);
    });
  });

  group('langkah Jadwal admin', () {
    testWidgets('galat membaca slot: bentrok tentor dan fasilitator belum diperiksa, dengan Coba lagi', (tester) async {
      tester.view.physicalSize = const Size(1280, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = RepoHitung()
        ..isiProgram(
          _pid,
          const ProgramBimbel(
            id: _pid,
            judul: 'Program Uji',
            status: StatusProgram.terbit,
            pertemuanDibuat: true,
            kelas: ['A', 'B'],
            mapel: [Mapel(id: 'pu', nama: 'Penalaran Umum', singkatan: 'PU')],
            fase: [Fase(no: 1, nama: 'Fase 1', mulai: '2027-03-01', selesai: '2027-03-14')],
          ),
        )
        ..isiPertemuan(_pid, [
          Pertemuan(id: 'A_pu_1', kelas: 'A', mapel: 'pu', fase: 1, mulai: DateTime.utc(2027, 3, 2, 2), selesai: DateTime.utc(2027, 3, 2, 4)),
          Pertemuan(id: 'B_pu_1', kelas: 'B', mapel: 'pu', fase: 1, mulai: DateTime.utc(2027, 3, 3, 2), selesai: DateTime.utc(2027, 3, 3, 4)),
        ])
        ..gagal(KunciRepo.slot(_pid), _tidakTerjangkau());
      addTearDown(repo.tutup);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: overrideBimbel(repo: repo, fungsi: FakeFungsiBimbel(), uid: uidAdminContoh),
          child: const MaterialApp(home: Scaffold(body: LangkahJadwal(programId: _pid))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Daftar slot belum bisa dimuat'), findsOneWidget, reason: 'pemeriksaan bentrok orang berhenti tanpa kabar');
      expect(_coba(), findsOneWidget);
      final awal = repo.hitung(KunciRepo.slot(_pid));

      await _ketuk(tester, _coba());
      expect(repo.hitung(KunciRepo.slot(_pid)), greaterThan(awal), reason: 'Coba lagi harus membuka langganan baru ke sumber');

      repo.isiSlot(_pid, const []);
      await tester.pumpAndSettle();
      expect(find.textContaining('Daftar slot belum bisa dimuat'), findsNothing);
    });
  });
}
