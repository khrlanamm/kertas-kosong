import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart' show PendaftarProgram;
import 'package:portal/data/bimbel/model_kabar.dart' show BerkasJawaban, IsianKabar;
import 'package:portal/data/bimbel/model_presensi.dart' show Hadiah, Koreksi, Skor;
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show JenisProgram, Pengguna, StatusPendaftar;
import 'package:portal/halaman/bimbel/privasi/bagian_data.dart' show IsiHadiah, IsiKoreksi, IsiPoin, IsiProfil, MemuatBagian;
import 'package:portal/halaman/bimbel/privasi/data_saya_provider.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/widget/kartu_bagian.dart';
import 'package:portal/widget/bimbel/berkas_pendaftaran.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../rute/bantu_rute.dart';
import 'bantu_privasi.dart';
import '../bantu/bantu_telusur.dart';

const String _teksGagal = 'Bagian ini belum bisa dimuat. Periksa koneksi lalu coba lagi.';
final String _judulProgram = programContoh().judul;
final _galatJaringan = FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');

void _isiSemua(FakeRepoBimbel repo) {
  isiLengkap(repo);
  repo
    ..isiProgram('seminar-1', programContoh(nama: 'seminar lama dengan kuota besar'))
    ..isiPendaftarSaya('seminar-1', uidSaya, pendaftarPeserta(pid: 'seminar-1', status: StatusPendaftar.menunggu, foto: ''));
}

Future<HasilPasang> _pasangLengkap(WidgetTester tester, {double lebar = 390, double tinggi = 844, double skala = 1.0}) => pasangDataSaya(
  tester,
  isi: _isiSemua,
  sesi: [sesiContoh()],
  ujian: [ujianContoh()],
  pendaftaranLama: [pendaftarLama('seminar-1'), pendaftarLama(idProgramContoh)],
  lebar: lebar,
  tinggi: tinggi,
  skala: skala,
);

Finder _tombol(String teks) => find.ancestor(of: find.text(teks), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));

Future<void> _tekan(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f.first);
  await tester.pump();
  await tester.tap(f.first);
  await tester.pumpAndSettle();
}

/// Tanda memuat di dalam bagian berjudul [judul].
Finder _memuatDi(String judul) => find.descendant(of: find.byWidgetPredicate((w) => w is KartuBagian && w.judul == judul), matching: find.byType(MemuatBagian));

bool _aktif(WidgetTester tester, Finder f) => tester.widget<ButtonStyleButton>(f.first).onPressed != null;

Future<void> _isiKonfirmasi(WidgetTester tester, String kata) async {
  await tester.enterText(find.byType(TextField), kata);
  await tester.pump();
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  testWidgets('Profil: waktu persetujuan tampil bila tercatat, tanpa baris kosong pada akun lama', (tester) async {
    Finder pada() => find.descendant(of: find.byType(IsiProfil), matching: find.text('Disetujui pada'));
    Future<void> pasang(Map<String, Object?> isi) =>
        pasangDataSaya(tester, pengguna: Pengguna.dariMap(uidSaya, {...penggunaContoh().keSimpan(), ...isi}));
    await pasang({'setujuPada': Timestamp.fromDate(DateTime.utc(2027, 1, 5, 3))});
    expect(pada(), findsOneWidget);
    expect(find.descendant(of: find.byType(IsiProfil), matching: find.text('Selasa, 5 Januari 2027, 10.00 WIB')), findsOneWidget);
    await pasang(const {});
    expect(pada(), findsNothing);
  });

  testWidgets('Profil: jenis akun tentor "Anggota", bukan "Siswa"; admin "Admin"', (tester) async {
    Finder jenis(String label) => find.descendant(of: find.byType(IsiProfil), matching: find.text(label));
    await pasangDataSaya(
      tester,
      isi: (repo) => isiLengkap(repo, anggota: anggotaDiterima(PeranProgram.tentor, uid: uidSaya), pendaftar: pendaftarTentor()),
    );
    expect(jenis('Anggota'), findsOneWidget);
    expect(jenis('Siswa'), findsNothing);
    await pasangDataSaya(tester, isi: isiKosong, admin: true);
    expect(jenis('Admin'), findsOneWidget);
    expect(jenis('Anggota'), findsNothing);
  });

  testWidgets('poin ribuan ditulis dengan titik di semua bagian poin (A-216)', (tester) async {
    const uid = uidPesertaContoh;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              const IsiPoin(skor: Skor(uid: uid, nama: 'Rani P.', poin: 2030, hadir: 3, hadiah: 3000, koreksi: -1000), posisi: null, peringkatGagal: false),
              const IsiKoreksi(daftar: [Koreksi(id: 'k1', uid: uid, delta: -1000, alasan: 'Salah catat'), Koreksi(id: 'k2', uid: uid, delta: 1000, alasan: 'Membantu panitia')]),
              const IsiHadiah(daftar: [Hadiah(id: 'h1', uid: uid, kampanyeId: 'kam-1', judul: 'Juara Tryout', poin: 1000)]),
            ],
          ),
        ),
      ),
    );
    for (final teks in ['2.030', '3.000', '-1.000', 'Kurang 1.000 poin', 'Tambah 1.000 poin', 'Juara Tryout: 1.000 poin']) {
      expect(find.text(teks), findsOneWidget, reason: teks);
    }
  });

  group('semua bagian', () {
    testWidgets('peserta diterima melihat semua datanya', (tester) async {
      await _pasangLengkap(tester);

      expect(tester.takeException(), isNull);
      // Profil dan keanggotaan.
      expect(find.text('Profil'), findsOneWidget);
      expect(find.text('rani@contoh.id'), findsWidgets);
      expect(find.text(_judulProgram), findsWidgets);
      expect(find.text('Peserta'), findsWidgets);
      expect(find.text('Diterima'), findsWidgets);
      // Pendaftaran lengkap: jawaban pertanyaan, izin orang tua, persetujuan, versi, waktu.
      // Juga di pendaftaran program lain.
      expect(find.text('Jawabanmu'), findsWidgets);
      expect(find.text('Dari mana kamu tahu program ini?'), findsWidgets);
      expect(find.textContaining('JAWABAN-ASAL-LENGKAP'), findsWidgets);
      expect(find.text('Izin orang tua atau wali'), findsWidgets);
      expect(find.text(Kontrak.versiKebijakan), findsWidgets);
      expect(find.textContaining('Disetujui pada'), findsWidgets);
      expect(find.text('Silakan cek jadwal kelas.'), findsWidgets);
      expect(find.text('17 Mei 2009'), findsWidgets);
      // Poin dan peringkat.
      expect(find.text('42'), findsOneWidget);
      expect(find.text('2 dari 3'), findsOneWidget);
      // Riwayat hadir, koreksi, abstrak.
      expect(find.text('Total 2 kali hadir'), findsOneWidget);
      expect(find.textContaining('dicatat manual oleh panitia'), findsOneWidget);
      expect(find.textContaining('KOREKSI-ALASAN'), findsOneWidget);
      expect(find.text('HADIAH-JUDUL Juara Tryout: 25 poin'), findsOneWidget);
      expect(find.text('HADIAH-CATATAN Peringkat 1'), findsOneWidget);
      expect(find.textContaining('ABSTRAK-TEKS'), findsOneWidget);
      expect(find.textContaining('Status: Diterima (5 poin)'), findsOneWidget);
      // Tryout dan pendaftaran lain.
      expect(find.text('Tryout UTBK Contoh'), findsOneWidget);
      expect(find.textContaining('skor rata-rata 612,50'), findsOneWidget);
      expect(find.text('Pendaftaran di program lain'), findsOneWidget);
      expect(find.text('Seminar Contoh'), findsOneWidget);
      // Aksi dan keterangan.
      expect(find.text('Keluar dari program'), findsWidgets);
      expect(find.text('Hapus akun saya'), findsWidgets);
      expect(find.text('Minta rekaman diturunkan'), findsOneWidget);
      expect(find.text('Buka halaman kontak'), findsOneWidget);
      expect(find.textContaining('jejak tindakan pengurus', findRichText: true, skipOffstage: false), findsWidgets);
    });

    testWidgets('pendaftaran di program lain mengantar ke halaman programnya, kecuali program yang tidak terbaca (A-199)', (tester) async {
      await _pasangLengkap(tester);
      await _tekan(tester, _tombol('Buka halaman program'));
      expect(find.text('program seminar-1'), findsOneWidget);
      await pasangDataSaya(
        tester,
        isi: (repo) {
          _isiSemua(repo);
          repo.isiProgram('seminar-1', null);
        },
        pendaftaranLama: [pendaftarLama('seminar-1'), pendaftarLama(idProgramContoh)],
      );
      expect(find.text('Hapus pendaftaran ini'), findsOneWidget);
      expect(find.text('Buka halaman program'), findsNothing);
    });

    testWidgets('dibuka dari tombol hapus akun di Profil (?bagian=hapus-akun): blok Hapus akun saya langsung terlihat', (tester) async {
      await pasangDataSaya(tester, isi: _isiSemua, sesi: [sesiContoh()], ujian: [ujianContoh()], awal: '/data-saya?bagian=hapus-akun');
      await tester.pumpAndSettle();
      final layar = tester.getRect(find.byType(Scaffold).first);
      final tombol = tester.getRect(_tombol('Hapus akun saya').first);
      expect(layar.contains(tombol.center), isTrue, reason: 'tombol hapus akun terlihat tanpa menggulir');
      expect(tester.getRect(find.text('Lompat ke bagian')).bottom, lessThan(layar.top), reason: 'halaman sudah tergulir ke bawah');
    });

    testWidgets('bagian yang tidak dikenal diabaikan: halaman dibuka dari atas', (tester) async {
      await pasangDataSaya(tester, isi: _isiSemua, awal: '/data-saya?bagian=entah');
      await tester.pumpAndSettle();
      expect(find.text('Lompat ke bagian'), findsOneWidget);
      expect(tester.getRect(find.text('Lompat ke bagian')).top, greaterThan(0));
    });

    testWidgets('tentor hanya melihat bagian yang berlaku untuk staf', (tester) async {
      await pasangDataSaya(
        tester,
        isi: (repo) => isiLengkap(
          repo,
          anggota: anggotaDiterima(PeranProgram.tentor, uid: uidSaya),
          pendaftar: pendaftarTentor(),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Tentor'), findsWidgets);
      expect(find.text('Matematika, Fakultas Contoh, Universitas Contoh (masuk 2023)'), findsOneWidget);
      expect(find.text('Mengajar privat dua tahun.'), findsOneWidget);
      expect(find.text('Poin dan peringkat'), findsNothing);
      expect(find.text('Riwayat hadir'), findsNothing);
      expect(find.text('Abstrak'), findsNothing);
      expect(find.text('Foto di pendaftaran'), findsWidgets);
    });

    testWidgets('peserta yang masih menunggu belum punya poin dan hadir', (tester) async {
      await pasangDataSaya(
        tester,
        isi: (repo) => isiLengkap(repo, anggota: anggotaMenunggu(PeranProgram.peserta), pendaftar: pendaftarPeserta(status: StatusPendaftar.menunggu)),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Menunggu verifikasi'), findsWidgets);
      expect(find.text('Poin dan peringkat'), findsNothing);
      expect(find.text('Riwayat hadir'), findsNothing);
    });
  });

  group('kosong, memuat, galat', () {
    testWidgets('tanpa keanggotaan: pesan kosong tiap bagian dan tanpa tombol keluar program', (tester) async {
      await pasangDataSaya(tester, isi: (repo) => isiKosong(repo));
      expect(tester.takeException(), isNull);
      expect(find.text('Kamu belum bergabung di program bimbel mana pun.'), findsOneWidget);
      expect(find.text('Tidak ada pendaftaran di program lain.'), findsOneWidget);
      expect(find.text('Belum ada tryout yang kamu kerjakan.'), findsOneWidget);
      expect(find.text('Pendaftaran'), findsNothing);
      expect(find.text('Keluar dari program'), findsNothing);
      expect(find.text('Hapus akun saya'), findsWidgets);
      // Profil tetap tampil.
      expect(find.text('Rani Contoh'), findsOneWidget);
    });

    testWidgets('profil belum dibuat tampil sebagai kosong', (tester) async {
      await pasangDataSaya(tester, isi: (repo) => isiKosong(repo), tanpaProfil: true);
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Profil belum dibuat'), findsOneWidget);
    });

    testWidgets('memuat: penanda memuat tampil dan unduhan dinonaktifkan', (tester) async {
      await pasangDataSaya(tester, tunggu: false);
      expect(find.text('Memuat...'), findsWidgets);
      expect(_aktif(tester, _tombol('Unduh data saya')), isFalse);
      expect(find.text('Tombol unduh aktif setelah semua bagian selesai dimuat.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('galat membaca keanggotaan: pesan dan tombol coba lagi', (tester) async {
      await pasangDataSaya(
        tester,
        isi: (repo) => repo.gagal(KunciRepo.keanggotaan(uidSaya), FirebaseException(plugin: 'cloud_firestore', code: 'unavailable')),
      );
      expect(find.text(_teksGagal), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
      expect(find.text('Rani Contoh'), findsOneWidget);
      expect(find.text('Ada bagian yang gagal dimuat dan tidak ikut diunduh.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('galat satu bagian tidak mematikan bagian lain', (tester) async {
      await pasangDataSaya(
        tester,
        isi: (repo) {
          isiLengkap(repo);
          repo.gagal(KunciRepo.skorSaya(idProgramContoh, uidSaya), FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
        },
      );
      expect(find.text(_teksGagal), findsOneWidget);
      expect(find.textContaining('JAWABAN-ASAL-LENGKAP'), findsWidgets);
      expect(find.text('Total 2 kali hadir'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Coba lagi: bagian yang gagal menampilkan tanda memuat lalu isinya, bagian lain tidak berkedip', (tester) async {
      var dibaca = 0;
      final jawaban = Completer<Skor?>();
      await pasangDataSaya(
        tester,
        isi: isiLengkap,
        tambahan: [
          skorProgramSayaProvider.overrideWith((ref, k) => ++dibaca == 1 ? Stream.error(_galatJaringan) : Stream.fromFuture(jawaban.future)),
        ],
      );
      expect(find.text(_teksGagal), findsOneWidget);
      await tester.ensureVisible(find.text('Coba lagi'));
      await tester.tap(find.text('Coba lagi'));
      await tester.pump();
      await tester.pump();
      expect(find.text(_teksGagal), findsNothing);
      expect(_memuatDi('Poin dan peringkat'), findsOneWidget);
      expect(find.byType(MemuatBagian), findsOneWidget, reason: 'bagian lain tetap menampilkan isinya');

      jawaban.complete(skorSaya());
      await tester.pumpAndSettle();
      expect(find.byType(MemuatBagian), findsNothing);
      expect(find.text('42'), findsOneWidget);
    });

    testWidgets('Coba lagi: pendaftaran di program lain yang gagal juga menampilkan tanda memuat lalu isinya', (tester) async {
      var dibaca = 0;
      final jawaban = Completer<PendaftarProgram?>();
      await pasangDataSaya(
        tester,
        isi: _isiSemua,
        pendaftaranLama: [pendaftarLama('seminar-1'), pendaftarLama(idProgramContoh)],
        tambahan: [
          pendaftarProgramSayaProvider.overrideWith((ref, k) {
            if (k.pid != 'seminar-1') return Stream.value(pendaftarPeserta());
            return ++dibaca == 1 ? Stream.error(_galatJaringan) : Stream.fromFuture(jawaban.future);
          }),
        ],
      );
      expect(find.text(_teksGagal), findsOneWidget);
      await tester.ensureVisible(find.text('Coba lagi'));
      await tester.tap(find.text('Coba lagi'));
      await tester.pump();
      await tester.pump();
      expect(find.text(_teksGagal), findsNothing);
      expect(_memuatDi('Pendaftaran di program lain'), findsOneWidget);
      expect(find.byType(MemuatBagian), findsOneWidget, reason: 'bagian lain tetap menampilkan isinya');

      jawaban.complete(pendaftarPeserta(pid: 'seminar-1', status: StatusPendaftar.menunggu, foto: ''));
      await tester.pumpAndSettle();
      expect(find.byType(MemuatBagian), findsNothing);
      expect(find.text(_teksGagal), findsNothing);
    });

    testWidgets('peringkat gagal dimuat: poin tetap tampil', (tester) async {
      await pasangDataSaya(
        tester,
        isi: (repo) {
          isiLengkap(repo);
          repo.gagal(KunciRepo.peringkat(idProgramContoh), FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'));
        },
      );
      expect(find.text('42'), findsOneWidget);
      expect(find.text('Belum bisa dimuat'), findsOneWidget);
    });
  });

  group('foto di pendaftaran', () {
    testWidgets('tombol memanggil ambilFoto lalu menampilkan dan menyembunyikan foto', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAmbilFoto, {'tipe': 'image/png', 'base64': pngKecilBase64});
      await pasangDataSaya(tester, isi: isiLengkap, fungsi: fungsi);

      expect(find.byType(Image), findsNothing);
      await _tekan(tester, find.text('Tampilkan foto saya'));

      final panggilan = fungsi.panggilanUntuk(Kontrak.callableAmbilFoto);
      expect(panggilan, hasLength(1));
      expect(panggilan.single.data['programId'], idProgramContoh);
      expect(find.byType(Image), findsOneWidget);
      expect(find.bySemanticsLabel('Foto di pendaftaran milikmu'), findsOneWidget);

      await _tekan(tester, find.text('Sembunyikan foto'));
      expect(find.byType(Image), findsNothing);
      expect(find.text('Tampilkan foto saya'), findsOneWidget);
    });

    testWidgets('galat ambilFoto menampilkan pesan dan tombol bisa dicoba lagi', (tester) async {
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableAmbilFoto, const GalatBimbel(kode: 'not-found', pesan: 'Foto tidak ditemukan.'));
      await pasangDataSaya(tester, isi: isiLengkap, fungsi: fungsi);
      await _tekan(tester, find.text('Tampilkan foto saya'));
      expect(find.text('Foto tidak ditemukan.'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(_aktif(tester, _tombol('Tampilkan foto saya')), isTrue);
    });

    testWidgets('tombol dinonaktifkan selama foto dimuat', (tester) async {
      final fungsi = FakeFungsiBimbel();
      final tahan = fungsi.tahan(Kontrak.callableAmbilFoto);
      await pasangDataSaya(tester, isi: isiLengkap, fungsi: fungsi);
      final f = find.text('Tampilkan foto saya');
      await tester.ensureVisible(f);
      await tester.tap(f);
      await tester.pump();
      expect(find.text('Memuat foto...'), findsOneWidget);
      expect(_aktif(tester, _tombol('Memuat foto...')), isFalse);
      tahan.complete({'tipe': 'image/png', 'base64': pngKecilBase64});
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('pendaftaran tanpa foto tidak menawarkan tombol', (tester) async {
      await pasangDataSaya(tester, isi: (repo) => isiLengkap(repo, pendaftar: pendaftarPeserta(foto: '')));
      expect(find.text('Tampilkan foto saya'), findsNothing);
      expect(find.text('Tidak ada foto yang tersimpan untuk pendaftaranmu.'), findsOneWidget);
    });
  });

  group('foto profil', () {
    testWidgets('dimuat hanya saat tombol ditekan lewat ambilFoto aksi akun, lalu tampil dan bisa disembunyikan', (tester) async {
      final h = await pasangDataSaya(tester, isi: isiLengkap);
      expect(find.text('Foto profil'), findsOneWidget);
      expect(h.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto), isEmpty);
      await _tekan(tester, find.text('Tampilkan foto profil'));
      expect(h.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoAkun).single.data, {'aksi': Kontrak.aksiAmbilFotoAkun});
      expect(find.bySemanticsLabel('Foto profil milikmu'), findsOneWidget);
      await _tekan(tester, find.text('Sembunyikan foto'));
      expect(find.text('Tampilkan foto profil'), findsOneWidget);
    });

    testWidgets('belum ada foto di profil: keterangan, tanpa gambar', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAmbilFoto, {'ada': false}, aksi: Kontrak.aksiAmbilFotoAkun);
      await pasangDataSaya(tester, isi: isiLengkap, fungsi: fungsi);
      await _tekan(tester, find.text('Tampilkan foto profil'));
      expect(find.text('Belum ada foto profil.'), findsOneWidget);
      expect(find.bySemanticsLabel('Foto profil milikmu'), findsNothing);
    });

    testWidgets('galat ditampilkan dan tombol bisa dicoba lagi', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..aturGalat(Kontrak.callableAmbilFoto, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau), aksi: Kontrak.aksiAmbilFotoAkun);
      await pasangDataSaya(tester, isi: isiLengkap, fungsi: fungsi);
      await _tekan(tester, find.text('Tampilkan foto profil'));
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      expect(_aktif(tester, _tombol('Tampilkan foto profil')), isTrue);
    });
  });

  group('jawaban berkas', () {
    const berkas = IsianKabar.berkas(BerkasJawaban(nama: 'rapor.pdf', tipe: 'application/pdf', ukuran: 2048, path: 'jawabanDaftar/prog/uid/asal'));

    testWidgets('tampil nama dan ukurannya, isinya diambil hanya saat dibuka lewat ambilFoto aksi jawaban', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..atur(Kontrak.callableAmbilFoto, {'tipe': 'application/pdf', 'base64': base64Encode([37, 80, 68, 70]), 'nama': 'rapor.pdf'}, aksi: Kontrak.aksiAmbilFotoJawaban);
      await pasangDataSaya(tester, isi: (repo) => isiLengkap(repo, pendaftar: pendaftarPeserta(isian: const {'asal': berkas})), fungsi: fungsi);
      expect(find.text('rapor.pdf (2 KB)'), findsOneWidget);
      expect(fungsi.panggilanUntuk(Kontrak.callableAmbilFoto), isEmpty);
      await _tekan(tester, find.byKey(const ValueKey('lihat-berkas-asal')));
      final p = fungsi.panggilanUntuk(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoJawaban).single;
      expect(p.data, {'aksi': Kontrak.aksiAmbilFotoJawaban, 'programId': idProgramContoh, 'qid': 'asal'});
      expect(tester.widget<DialogBerkasPendaftaran>(find.byType(DialogBerkasPendaftaran)).pengirim, isEmpty, reason: 'berkas sendiri memakai nama aslinya');
    });

    testWidgets('jalur Storage tidak ikut unduhan', (tester) async {
      final h = await pasangDataSaya(tester, isi: (repo) => isiLengkap(repo, pendaftar: pendaftarPeserta(isian: const {'asal': berkas})));
      await _tekan(tester, find.text('Unduh data saya'));
      final isi = h.unduhan.daftar.single.isi;
      expect(isi, contains('rapor.pdf'));
      expect(isi, isNot(contains('jawabanDaftar/')));
    });
  });

  group('unduh data saya', () {
    testWidgets('foto profil yang tidak ada atau gagal dimuat tidak menggagalkan unduhan', (tester) async {
      final kosong = FakeFungsiBimbel()..atur(Kontrak.callableAmbilFoto, {'ada': false}, aksi: Kontrak.aksiAmbilFotoAkun);
      final a = await pasangDataSaya(tester, isi: isiLengkap, fungsi: kosong);
      await _tekan(tester, find.text('Unduh data saya'));
      expect((jsonDecode(a.unduhan.daftar.single.isi) as Map)['adaFotoAkun'], isFalse);

      final gagal = FakeFungsiBimbel()
        ..aturGalat(Kontrak.callableAmbilFoto, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau), aksi: Kontrak.aksiAmbilFotoAkun);
      final b = await pasangDataSaya(tester, isi: isiLengkap, fungsi: gagal);
      await _tekan(tester, find.text('Unduh data saya'));
      final j = jsonDecode(b.unduhan.daftar.single.isi) as Map;
      expect(j.containsKey('adaFotoAkun'), isFalse);
      expect(j['profil'], isNotNull);
      expect(find.text('Data kamu sudah diunduh.'), findsOneWidget);
    });

    testWidgets('berkas JSON berisi data yang termuat dan tidak memuat foto', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAmbilFoto, {'tipe': 'image/png', 'base64': pngKecilBase64});
      final h = await pasangDataSaya(tester, isi: _isiSemua, fungsi: fungsi, sesi: [sesiContoh()], ujian: [ujianContoh()]);
      // Tampilkan foto lebih dulu: byte foto ada di memori layar, tetapi tidak boleh masuk berkas.
      await _tekan(tester, find.text('Tampilkan foto saya'));
      expect(find.byType(Image), findsOneWidget);

      expect(_aktif(tester, _tombol('Unduh data saya')), isTrue);
      await _tekan(tester, find.text('Unduh data saya'));

      expect(h.unduhan.daftar, hasLength(1));
      final u = h.unduhan.daftar.single;
      expect(u.nama, 'data-saya-2027-03-15.json');
      expect(u.mime, 'application/json');
      expect(u.isi, isNot(contains(pngKecilBase64)));
      expect(u.isi.toLowerCase(), isNot(contains('base64')));

      final j = jsonDecode(u.isi) as Map<String, dynamic>;
      expect(j['judul'], 'Data saya di Portal Ayo Kuliah');
      expect(j['diunduhPada'], '2027-03-15T05:00:00.000Z');
      expect(j['versiKebijakan'], Kontrak.versiKebijakan);
      expect(j['profil']['email'], 'rani@contoh.id');
      expect(j['keanggotaan']['peran'], 'peserta');
      expect(j['pendaftaran']['adaFoto'], isTrue);
      expect(j['pendaftaran'].containsKey('fotoPath'), isFalse);
      expect(j['pendaftaran']['data']['isian']['asal']['teks'], contains('JAWABAN-ASAL-LENGKAP'));
      expect(j['pendaftaran']['data']['setuju']['izinOrangTua'], isTrue);
      expect(j['pendaftaran']['data']['setuju']['versi'], Kontrak.versiKebijakan);
      // Foto Profil: hanya keberadaannya, tanpa gambar.
      expect(j['adaFotoAkun'], isTrue);
      expect(j['pendaftaran']['data']['setuju']['pada'], '2027-01-10T03:00:00.000Z');
      expect(j['poin']['poin'], 42);
      expect(j['riwayatHadir'], hasLength(2));
      expect(j['koreksiPoin'], hasLength(1));
      expect(j['hadiahPoin'], [
        {'judul': 'HADIAH-JUDUL Juara Tryout', 'catatan': 'HADIAH-CATATAN Peringkat 1', 'poin': 25, 'waktu': '2027-02-06T03:00:00.000Z'},
      ]);
      expect(jsonEncode(j), isNot(contains('uid-admin-RAHASIA')));
      expect(j['abstrak'].single['status'], 'diterima');
      expect(j['tryout'].single['judul'], 'Tryout UTBK Contoh');
      expect(j['bagianGagalDimuat'], isEmpty);
      expect(find.text('Data kamu sudah diunduh.'), findsOneWidget);
    });

    testWidgets('unduhan gagal menampilkan pesan galat', (tester) async {
      final h = await pasangDataSaya(tester, isi: isiLengkap);
      h.unduhan.galat = UnsupportedError('hanya web');
      await _tekan(tester, find.text('Unduh data saya'));
      expect(find.text('Data belum bisa diunduh. Coba lagi lewat browser.'), findsOneWidget);
      expect(h.unduhan.daftar, isEmpty);
    });

    testWidgets('bagian yang gagal dimuat dicatat dan tidak ikut', (tester) async {
      final h = await pasangDataSaya(
        tester,
        isi: (repo) {
          isiLengkap(repo);
          repo.gagal(KunciRepo.koreksiSaya(idProgramContoh, uidSaya), FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'));
        },
      );
      await _tekan(tester, find.text('Unduh data saya'));
      final j = jsonDecode(h.unduhan.daftar.single.isi) as Map<String, dynamic>;
      expect(j.containsKey('koreksiPoin'), isFalse);
      expect(j['bagianGagalDimuat'], ['koreksiPoin']);
      expect(j['riwayatHadir'], hasLength(2));
    });
  });

  // Halaman ini hanya membaca poin, hadir, koreksi, hadiah, dan abstrak program keanggotaan sekarang (A-97).
  group('pernah ikut program lain', () {
    const kalimat =
        'Poin, riwayat hadir, koreksi poin, hadiah poin, dan abstrak dari program bimbel lain yang pernah kamu ikuti belum tampil di sini '
        'dan belum ikut terunduh. Kamu bisa memintanya lewat halaman kontak.';
    // Yang ditolak bisa saja pernah diterima, dan pendaftarannya tidak mencatat itu.
    const bersyarat =
        'Bila kamu pernah diterima di program bimbel lain, poin, riwayat hadir, koreksi poin, hadiah poin, dan abstrakmu di sana belum tampil '
        'di sini dan belum ikut terunduh. Kamu bisa memintanya lewat halaman kontak.';

    for (final (nama, lain, disebut) in [
      ('bimbel', pendaftarPeserta(pid: 'prog-lama'), kalimat),
      ('bimbel yang menolaknya', pendaftarPeserta(pid: 'prog-lama', status: StatusPendaftar.ditolak), bersyarat),
      ('seminar', pendaftarPeserta(pid: 'prog-lama', jenis: JenisProgram.seminar), null),
      ('bimbel sebagai tentor', pendaftarPeserta(pid: 'prog-lama', peran: PeranProgram.tentor), null),
    ]) {
      testWidgets('$nama: data yang belum terbaca ${disebut != null ? 'disebut di layar dan di unduhan' : 'tidak ada, jadi tidak disebut'}', (tester) async {
        final h = await pasangDataSaya(
          tester,
          isi: (repo) {
            isiLengkap(repo);
            repo
              ..isiProgram('prog-lama', programContoh(id: 'prog-lama'))
              ..isiPendaftarSaya('prog-lama', uidSaya, lain);
          },
          pendaftaranLama: [pendaftarLama('prog-lama')],
        );
        expect(find.text(kalimat), disebut == kalimat ? findsOneWidget : findsNothing);
        expect(find.text(bersyarat), disebut == bersyarat ? findsOneWidget : findsNothing);
        await _tekan(tester, _tombol('Unduh data saya'));
        final j = jsonDecode(h.unduhan.daftar.single.isi) as Map<String, dynamic>;
        expect(j['pendaftaranLain'], hasLength(1));
        expect(j['catatan'], disebut != null ? endsWith(' $disebut') : isNot(contains('halaman kontak')));
      });
    }
  });

  testWidgets('Keluar dari program dan Hapus akun menyebut semua yang terhapus, juga jawaban formulir kabar, dan yang tetap ada', (tester) async {
    Finder diDialog(String teks) => find.descendant(of: find.byType(AlertDialog), matching: find.textContaining(teks));
    await pasangDataSaya(tester, isi: isiLengkap);
    expect(find.textContaining('poin, riwayat hadir, koreksi poin, hadiah poin, abstrak, sertifikat, '), findsOneWidget, reason: 'kalimat pembuka');
    expect(find.textContaining('jawaban formulir kabar beserta berkasnya'), findsNWidgets(2), reason: 'penjelasan Keluar dan Hapus akun');
    expect(find.textContaining('Profilmu (termasuk nomor HP, alamat, dan foto profil) dan hasil tryoutmu tetap sampai akun dihapus.'), findsOneWidget);

    await _tekan(tester, _tombol('Keluar dari program'));
    expect(diDialog('foto dan berkas pendaftaran, jawaban formulir kabar beserta berkasnya, dan sertifikatmu di program ini dihapus permanen'), findsOneWidget);
    expect(diDialog('Hasil tryoutmu tetap tersimpan sampai akunmu dihapus. Akunmu dan data di profilmu tetap ada.'), findsOneWidget);
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();

    await _tekan(tester, _tombol('Hapus akun saya'));
    expect(diDialog('foto profil, jawaban dan berkas pendaftaran, jawaban formulir kabar beserta berkasnya, sertifikat, dan hasil tryoutmu dihapus permanen'), findsOneWidget);
  });

  group('keluar dari program', () {
    testWidgets('konfirmasi dengan kata pendek KELUAR (nama program ada di isi dialog), memanggil keluarProgram, lalu ke /daftar', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKeluarProgram, {'keluar': true});
      final h = await pasangDataSaya(tester, isi: isiLengkap, fungsi: fungsi);

      await _tekan(tester, _tombol('Keluar dari program'));
      expect(find.text('Keluar dari program?'), findsOneWidget);
      expect(find.descendant(of: find.byType(AlertDialog), matching: find.textContaining(_judulProgram)), findsOneWidget);
      expect(find.textContaining('Ketik KELUAR untuk melanjutkan', findRichText: true), findsWidgets);
      expect(fungsi.panggilanUntuk(Kontrak.callableKeluarProgram), isEmpty);

      // Kata yang salah (juga judul program, yang dulu diminta) belum membuka tombol; KELUAR membukanya, huruf kecil pun boleh.
      final dialogYa = find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton));
      await _isiKonfirmasi(tester, 'HAPUS');
      expect(tester.widget<FilledButton>(dialogYa).onPressed, isNull);
      await _isiKonfirmasi(tester, _judulProgram);
      expect(tester.widget<FilledButton>(dialogYa).onPressed, isNull);
      await _isiKonfirmasi(tester, ' keluar ');
      expect(tester.widget<FilledButton>(dialogYa).onPressed, isNotNull);
      await tester.tap(dialogYa);
      await tester.pumpAndSettle();

      final panggilan = fungsi.panggilanUntuk(Kontrak.callableKeluarProgram);
      expect(panggilan, hasLength(1));
      expect(panggilan.single.data, {'programId': idProgramContoh});
      // Daftar lengkap: keluar program bukan hapus akun dan bukan keluar akun, dan tidak ada callable lain yang ikut terpanggil.
      expect(fungsi.kunciPanggilan, [Kontrak.callableKeluarProgram]);
      expect(h.lama.hapusDipanggil, 0, reason: 'hapusAkunSaya tidak boleh terpanggil');
      expect(h.auth.keluarDipanggil, 0, reason: 'keluar akun tidak boleh terpanggil');
      expect(h.router.state.uri.path, '/daftar');
      expect(find.text('tujuan /daftar'), findsOneWidget);
    });

    testWidgets('batal tidak memanggil fungsi', (tester) async {
      final fungsi = FakeFungsiBimbel();
      final h = await pasangDataSaya(tester, isi: isiLengkap, fungsi: fungsi);
      await _tekan(tester, _tombol('Keluar dari program'));
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(fungsi.panggilan, isEmpty);
      expect(h.lama.hapusDipanggil, 0);
      expect(h.auth.keluarDipanggil, 0);
      expect(h.router.state.uri.path, '/data-saya');
    });

    testWidgets('galat server tampil sebagai pesan dan halaman tetap', (tester) async {
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableKeluarProgram, const GalatBimbel(kode: 'aborted', pesan: 'Server sedang sibuk. Coba lagi.'));
      final h = await pasangDataSaya(tester, isi: isiLengkap, fungsi: fungsi);
      await _tekan(tester, _tombol('Keluar dari program'));
      await _isiKonfirmasi(tester, 'KELUAR');
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
      await tester.pumpAndSettle();
      expect(find.text('Server sedang sibuk. Coba lagi.'), findsOneWidget);
      expect(h.router.state.uri.path, '/data-saya');
      expect(_aktif(tester, _tombol('Keluar dari program')), isTrue);
      expect(fungsi.kunciPanggilan, [Kontrak.callableKeluarProgram]);
      expect(h.lama.hapusDipanggil, 0);
      expect(h.auth.keluarDipanggil, 0);
    });

    testWidgets('tombol dinonaktifkan selama proses', (tester) async {
      final fungsi = FakeFungsiBimbel();
      final tahan = fungsi.tahan(Kontrak.callableKeluarProgram);
      await pasangDataSaya(tester, isi: isiLengkap, fungsi: fungsi);
      await _tekan(tester, _tombol('Keluar dari program'));
      await _isiKonfirmasi(tester, 'KELUAR');
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
      await tester.pump();
      await tester.pump();
      expect(_aktif(tester, _tombol('Keluar dari program')), isFalse);
      expect(_aktif(tester, _tombol('Hapus akun saya')), isFalse);
      tahan.complete({'keluar': true});
      await tester.pumpAndSettle();
    });
  });

  group('hapus akun', () {
    testWidgets('mengetik HAPUS memanggil fungsi lama, keluar, lalu ke /masuk', (tester) async {
      final h = await pasangDataSaya(tester, isi: isiLengkap);
      await _tekan(tester, _tombol('Hapus akun saya'));
      expect(find.text('Hapus akun?'), findsOneWidget);
      await _isiKonfirmasi(tester, 'HAPUS');
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
      await tester.pumpAndSettle();

      expect(h.lama.hapusDipanggil, 1);
      expect(h.auth.keluarDipanggil, 1);
      expect(h.fungsi.kunciPanggilan, isEmpty, reason: 'hapus akun lewat fungsi lama saja; tidak ada callable bimbel (mis. keluarProgram) yang ikut terpanggil');
      expect(h.router.state.uri.path, '/masuk');
    });

    testWidgets('galat membatalkan keluar dan menampilkan pesan', (tester) async {
      final lama = FungsiLamaPalsu()..galat = const GalatBimbel(kode: 'internal', pesan: 'Terjadi kesalahan di server. Coba lagi.');
      final h = await pasangDataSaya(tester, isi: isiLengkap, lama: lama);
      await _tekan(tester, _tombol('Hapus akun saya'));
      await _isiKonfirmasi(tester, 'HAPUS');
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
      await tester.pumpAndSettle();
      expect(lama.hapusDipanggil, 1);
      expect(h.auth.keluarDipanggil, 0);
      expect(h.fungsi.kunciPanggilan, isEmpty);
      expect(find.text('Terjadi kesalahan di server. Coba lagi.'), findsOneWidget);
      expect(h.router.state.uri.path, '/data-saya');
    });

    testWidgets('batal tidak menghapus apa pun', (tester) async {
      final h = await pasangDataSaya(tester, isi: isiLengkap);
      await _tekan(tester, _tombol('Hapus akun saya'));
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(h.lama.hapusDipanggil, 0);
      expect(h.auth.keluarDipanggil, 0);
      expect(h.fungsi.kunciPanggilan, isEmpty);
    });

    testWidgets('admin tidak bisa menghapus akun dan melihat penjelasannya', (tester) async {
      await pasangDataSaya(tester, isi: (repo) => isiKosong(repo), admin: true);
      expect(_aktif(tester, _tombol('Hapus akun saya')), isFalse);
      expect(find.textContaining('Akun admin tidak bisa dihapus dari sini'), findsOneWidget);
    });

    testWidgets('selama jenis akun belum diketahui, hapus akun tidak bisa ditekan', (tester) async {
      await pasangDataSaya(tester, isi: (repo) => isiKosong(repo), profilMemuat: true, tunggu: false);
      expect(_aktif(tester, _tombol('Hapus akun saya')), isFalse);
    });
  });

  group('rekaman', () {
    testWidgets('petunjuk menghubungi panitia tanpa fungsi atau tautan palsu', (tester) async {
      final fungsi = FakeFungsiBimbel();
      await pasangDataSaya(tester, isi: isiLengkap, fungsi: fungsi);
      expect(find.textContaining('hubungi panitia lewat halaman kontak'), findsOneWidget);
      expect(find.text('Buka halaman kontak'), findsOneWidget);
      expect(fungsi.panggilan, isEmpty);
    });
  });

  group('ukuran layar dan skala teks', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('data lengkap ${lebar.toInt()}x${tinggi.toInt()} skala $skala tanpa overflow', (tester) async {
          await _pasangLengkap(tester, lebar: lebar, tinggi: tinggi, skala: skala);
          // Telusuri seluruh halaman bertahap: dari kepala sampai tindakan di paling bawah.
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Semua datamu di portal',
            'Unduh data saya',
            'Profil',
            'rani@contoh.id',
            'Keanggotaan program',
            _judulProgram,
            'Pendaftaran',
            'Silakan cek jadwal kelas.',
            'Jawabanmu',
            'Hasil tryout',
            'Kelola datamu',
            'Keluar dari program',
            'Hapus akun saya',
            'Buka halaman kontak',
          ]));
          expect(h.memuat('JAWABAN-ASAL-LENGKAP'), isTrue);
        });

        testWidgets('kosong ${lebar.toInt()}x${tinggi.toInt()} skala $skala tanpa overflow', (tester) async {
          await pasangDataSaya(tester, isi: (repo) => isiKosong(repo), lebar: lebar, tinggi: tinggi, skala: skala);
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Semua datamu di portal',
            'Unduh data saya',
            'Profil',
            'rani@contoh.id',
            'Kamu belum bergabung di program bimbel mana pun.',
            'Tidak ada pendaftaran di program lain.',
            'Belum ada tryout yang kamu kerjakan.',
            'Kelola datamu',
            'Hapus akun saya',
            'Buka halaman kontak',
          ]));
          expect(h.ada('Keluar dari program'), isFalse, reason: 'tanpa keanggotaan tidak ada program untuk ditinggalkan');
        });

        testWidgets('galat ${lebar.toInt()}x${tinggi.toInt()} skala $skala tanpa overflow', (tester) async {
          await pasangDataSaya(
            tester,
            isi: (repo) => repo.gagal(KunciRepo.keanggotaan(uidSaya), FirebaseException(plugin: 'cloud_firestore', code: 'unavailable')),
            lebar: lebar,
            tinggi: tinggi,
            skala: skala,
          );
          expect(tester.takeException(), isNull);
          expect(find.text(_teksGagal), findsOneWidget);
        });
      }
    }

    testWidgets('dialog konfirmasi muat di layar terkecil dengan teks terbesar', (tester) async {
      await pasangDataSaya(tester, isi: isiLengkap, lebar: 360, tinggi: 640, skala: 2.0);
      await _tekan(tester, _tombol('Keluar dari program'));
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('memuat 360x640 skala 2.0 tanpa overflow', (tester) async {
      await pasangDataSaya(tester, tunggu: false, lebar: 360, tinggi: 640, skala: 2.0);
      final h = await telusuriSemua(tester);
      expect(h.teks, containsAll([
        'Semua datamu di portal',
        'Tombol unduh aktif setelah semua bagian selesai dimuat.',
        'Profil',
        'Keanggotaan program',
        'Memuat...',
        'Kelola datamu',
        'Hapus akun saya',
      ]));
    });
  });

  group('daftar lompat', () {
    testWidgets('tombol di atas membawa ke bagian yang dipilih', (tester) async {
      await _pasangLengkap(tester);
      final lompat = find.byKey(const ValueKey('data-saya-lompat'));
      expect(lompat, findsOneWidget);
      // Daftar lompat berada di atas bagian Profil.
      expect(tester.getTopLeft(lompat).dy, lessThan(tester.getTopLeft(find.text('Profil').first).dy));
      final judul = find.text('Kelola datamu');
      expect(tester.getTopLeft(judul).dy, greaterThan(844));
      await _tekan(tester, find.byKey(const ValueKey('lompat-kelola')));
      final atas = tester.getTopLeft(judul).dy;
      expect(atas, inInclusiveRange(0, 844 - 48));
      // Kedua tombol hapus akun tetap ada.
      expect(find.text('Hapus akun saya'), findsWidgets);
    });

    testWidgets('hanya bagian yang tampil yang punya tombol', (tester) async {
      await _pasangLengkap(tester);
      expect(find.byKey(const ValueKey('lompat-poin')), findsOneWidget);
      expect(find.byKey(const ValueKey('lompat-staf')), findsNothing);
      await _tekan(tester, find.byKey(const ValueKey('lompat-sertifikat')));
      expect(tester.getTopLeft(find.text('Sertifikat')).dy, inInclusiveRange(0, 844 - 48));
    });

    testWidgets('tombol memenuhi sasaran sentuh 48 dp', (tester) async {
      await _pasangLengkap(tester);
      for (final id in ['profil', 'keanggotaan', 'tryout', 'kelola']) {
        expect(tester.getSize(find.byKey(ValueKey('lompat-$id'))).height, greaterThanOrEqualTo(48), reason: id);
      }
    });
  });

  group('aksesibilitas', () {
    testWidgets('tombol utama memenuhi sasaran sentuh 48 dp', (tester) async {
      await _pasangLengkap(tester);
      for (final teks in ['Unduh data saya', 'Keluar dari program', 'Hapus akun saya', 'Buka halaman kontak', 'Tampilkan foto saya']) {
        final f = _tombol(teks).first;
        await tester.ensureVisible(f);
        await tester.pump();
        final ukuran = tester.getSize(f);
        expect(ukuran.height, greaterThanOrEqualTo(48), reason: teks);
        expect(ukuran.width, greaterThanOrEqualTo(48), reason: teks);
      }
    });

    testWidgets('judul bagian ditandai sebagai header', (tester) async {
      final handle = tester.ensureSemantics();
      await _pasangLengkap(tester);
      expect(tester.getSemantics(find.text('Profil').first), isSemantics(isHeader: true, label: 'Profil'));
      expect(tester.getSemantics(find.text('Keanggotaan program')), isSemantics(isHeader: true, label: 'Keanggotaan program'));
      handle.dispose();
    });
  });
}
