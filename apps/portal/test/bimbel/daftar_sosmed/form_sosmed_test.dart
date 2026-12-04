import 'dart:convert';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show Pengguna, Peran, Minat;
import 'package:portal/halaman/bimbel/daftar/form/penyedia_daftar.dart' show fotoLamaProvider;
import 'package:portal/layanan/bimbel/pilih_foto.dart' show siapkanFotoBersisiProvider;
import 'package:portal/widget/bimbel/bersama/provider_bersama.dart' show pembukaTautanProvider;

import '../bantu/bantu_seminar.dart';
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../daftar/bantu_daftar.dart';

// Formulir pendaftaran: kartu "Data dari akun" (Ubah), bagian "Syarat media sosial", dan pilihan foto formal dari
// pendaftaran sebelumnya (A-124 sampai A-127).

const _sosmedSemua = {
  'akun': {'instagram': Kontrak.akunSosmedBawaanInstagram, 'youtube': 'https://www.youtube.com/@kanal-uji'},
  'wajib': {
    'peserta': ['instagram', 'youtube'],
    'tentor': ['instagram'],
    'fasilitator': <String>[],
  },
};

/// Sisi terpanjang yang diminta pemerkecil bukti, untuk memastikan 1280 px.
final List<int> _sisiDiminta = [];
final List<String> _dibuka = [];

List<Override> _palsu({FotoLamaUji? fotoLama}) => [
  pilihFotoPalsu(pngKecil, nama: 'layar.png'),
  perkecilPalsu(jpegKecil),
  siapkanFotoBersisiProvider.overrideWithValue((bytes, {required sisiMaks}) async {
    _sisiDiminta.add(sisiMaks);
    return (bytes: jpegKecil, lebar: 720, tinggi: sisiMaks, tipe: 'image/jpeg');
  }),
  pembukaTautanProvider.overrideWithValue((url) async {
    _dibuka.add(url);
    return true;
  }),
  fotoLamaProvider.overrideWith((ref, pid) async => fotoLama),
];

typedef FotoLamaUji = ({String programId, String judul});

Future<Pasangan> _pasang(
  WidgetTester tester, {
  String peran = 'peserta',
  ProgramBimbel? program,
  PendaftarProgram? saya,
  Pengguna? pengguna,
  FakeFungsiBimbel? fungsi,
  FotoLamaUji? fotoLama,
  DateTime? sekarang,
}) {
  _sisiDiminta.clear();
  _dibuka.clear();
  final p = program ?? programDaftar(timpa: {'sosmed': _sosmedSemua});
  final repo = FakeRepoBimbel()
    ..isiProgram(p.id, p)
    ..isiPendaftarSaya(p.id, uidPesertaContoh, saya);
  return pasangDaftar(
    tester,
    lokasi: '/program/${p.id}/daftar/$peran',
    repo: repo,
    fungsi: fungsi ?? (FakeFungsiBimbel()..atur(Kontrak.callableDaftarProgram, {'status': 'menunggu'})),
    pengguna: pengguna,
    sekarang: sekarang,
    tambahan: _palsu(fotoLama: fotoLama),
    tinggi: 1600,
  );
}

Future<void> _centang(WidgetTester tester, String kunci) =>
    ketuk(tester, find.descendant(of: find.byKey(ValueKey(kunci)), matching: find.byType(Checkbox)));

Future<void> _lengkapiPeserta(WidgetTester tester, {bool foto = true}) async {
  if (foto) await ketuk(tester, find.byKey(const ValueKey('tombol-pilih-foto')));
  await isi(tester, 'isian-motivasi', motivasiSah);
  await _centang(tester, 'setuju-data');
  await _centang(tester, 'setuju-rekaman');
  await _centang(tester, 'setuju-kontrak');
}

Map<String, Object?> _payload(Pasangan p) => p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram).single.data;

void main() {
  setUpAll(siapkanLokal);

  group('kartu Data dari akun', () {
    testWidgets('kolom sah diringkas; Ubah membuka semuanya menjadi isian dengan nilai yang sama', (tester) async {
      await _pasang(tester, program: programDaftar());
      final kartu = find.byKey(const ValueKey('ringkasan-akun'));
      expect(kartu, findsOneWidget);
      for (final teks in ['Data dari akun', 'Rani Contoh', 'Email', '081234567890', 'Kota Contoh', 'SMA Contoh 1', 'Kelas XII', 'Teknik Contoh, Universitas Contoh', '20 Januari 2005', 'Tidak eligible']) {
        expect(find.descendant(of: kartu, matching: find.text(teks)), findsOneWidget, reason: teks);
      }
      expect(find.byKey(const ValueKey('isian-nama')), findsNothing);
      expect(find.byKey(const ValueKey('isian-email')), findsNothing);
      expect(find.text('Sekolah dan minat'), findsNothing);

      await ketuk(tester, find.byKey(const ValueKey('tombol-ubah-ringkasan')));
      expect(kartu, findsNothing);
      expect(tester.widget<TextFormField>(find.byKey(const ValueKey('isian-nama'))).controller!.text, 'Rani Contoh');
      expect(tester.widget<TextFormField>(find.byKey(const ValueKey('isian-sekolah'))).controller!.text, 'SMA Contoh 1');
      expect(find.byKey(const ValueKey('isian-email')), findsOneWidget);
      expect(find.text('Sekolah dan minat'), findsOneWidget);
    });

    testWidgets('nomor HP yang hanya lolos pola profil tetap menjadi isian dengan galatnya; kolom kosong juga isian', (tester) async {
      const pengguna = Pengguna(
        uid: uidPesertaContoh,
        nama: 'Rani Contoh',
        email: 'rani@contoh.id',
        peran: Peran.siswa,
        sekolah: 'SMA Contoh 1',
        kelas: 'Kelas XII',
        noHp: '0812-345',
        alamat: '',
        kota: 'Kota Contoh',
        minat: [Minat('Universitas Contoh', 'Teknik Contoh')],
        tanggalLahir: '2005-01-20',
        eligibleSnbp: 'tidak',
      );
      await _pasang(tester, program: programDaftar(), pengguna: pengguna);
      final kartu = find.byKey(const ValueKey('ringkasan-akun'));
      expect(find.descendant(of: kartu, matching: find.text('Rani Contoh')), findsOneWidget);
      expect(find.byKey(const ValueKey('isian-nohp')), findsOneWidget);
      expect(find.byKey(const ValueKey('isian-alamat')), findsOneWidget);
      expect(find.text('Lengkapi data berikut:'), findsOneWidget);
      // Galat nomor HP langsung terlihat tanpa menunggu diketik; alamat kosong belum ditandai.
      expect(find.text('Nomor HP tidak valid.'), findsOneWidget);
      expect(find.textContaining('Alamat'), findsWidgets);
    });

    testWidgets('payload tetap memuat data yang diringkas', (tester) async {
      final p = await _pasang(tester, program: programDaftar());
      await _lengkapiPeserta(tester);
      await ketuk(tester, find.byKey(const ValueKey('tombol-kirim')));
      final data = _payload(p)['data'] as Map;
      expect(data['nama'], 'Rani Contoh');
      expect(data['noHp'], '081234567890');
      expect(data['sekolah'], 'SMA Contoh 1');
      expect(data['tanggalLahir'], '2005-01-20');
      expect(_payload(p).containsKey('bukti'), isFalse, reason: 'program tanpa sosmed tidak meminta bukti');
      expect(find.text('Syarat media sosial'), findsNothing);
    });
  });

  group('Syarat media sosial', () {
    testWidgets('bukti wajib: galat per platform, tombol Buka, unggah diperkecil 1280 px, lalu payload memuat bukti', (tester) async {
      final p = await _pasang(tester);
      expect(find.text('Syarat media sosial'), findsWidgets);
      await ketuk(tester, find.byKey(const ValueKey('tombol-buka-instagram')));
      await ketuk(tester, find.byKey(const ValueKey('tombol-buka-youtube')));
      expect(_dibuka, [Kontrak.akunSosmedBawaanInstagram, 'https://www.youtube.com/@kanal-uji']);

      await _lengkapiPeserta(tester);
      await ketuk(tester, find.byKey(const ValueKey('tombol-kirim')));
      expect(p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram), isEmpty);
      expect(find.text('Bukti mengikuti Instagram belum diunggah.'), findsWidgets);
      expect(find.text('Bukti subscribe YouTube belum diunggah.'), findsWidgets);

      await ketuk(tester, find.byKey(const ValueKey('tombol-pilih-bukti-instagram')));
      await ketuk(tester, find.byKey(const ValueKey('tombol-pilih-bukti-youtube')));
      expect(_sisiDiminta, [1280, 1280]);
      expect(find.byKey(const ValueKey('pratinjau-bukti-instagram')), findsOneWidget);
      expect(find.byKey(const ValueKey('pratinjau-bukti-youtube')), findsOneWidget);
      await ketuk(tester, find.byKey(const ValueKey('tombol-kirim')));
      final bukti = _payload(p)['bukti'] as Map;
      expect(bukti.keys, unorderedEquals(['instagram', 'youtube']));
      expect(bukti['instagram'], {'tipe': 'image/jpeg', 'base64': base64Encode(jpegKecil)});
    });

    testWidgets('tentor hanya diwajibkan Instagram', (tester) async {
      await _pasang(tester, peran: 'tentor');
      expect(find.byKey(const ValueKey('tombol-pilih-bukti-instagram')), findsOneWidget);
      expect(find.byKey(const ValueKey('tombol-pilih-bukti-youtube')), findsNothing);
    });

    testWidgets('mode ubah: bukti tersimpan cukup, bisa dilihat lewat ambilFoto jenis, dan tidak dikirim ulang', (tester) async {
      final dasar = pendaftarContoh(nama: 'peserta dewasa tanpa wali, diterima berkelas');
      final saya = PendaftarProgram(
        uid: dasar.uid,
        programId: dasar.programId,
        email: dasar.email,
        jenis: dasar.jenis,
        peran: dasar.peran,
        status: dasar.status,
        kelas: dasar.kelas,
        data: dasar.data,
        fotoPath: dasar.fotoPath,
        buktiPath: const {PlatformSosmed.instagram: 'x', PlatformSosmed.youtube: 'y'},
      );
      final fungsi = FakeFungsiBimbel()
        ..atur(Kontrak.callableDaftarProgram, {'status': 'diterima'})
        ..atur(Kontrak.callableAmbilFoto, {'tipe': 'image/png', 'base64': base64Encode(pngKecil)});
      final p = await _pasang(tester, saya: saya, fungsi: fungsi);
      expect(find.text('Bukti Instagram sudah tersimpan. Unggah baru hanya kalau ingin menggantinya.'), findsOneWidget);
      await ketuk(tester, find.byKey(const ValueKey('lihat-bukti-youtube')));
      expect(fungsi.panggilanUntuk(Kontrak.callableAmbilFoto).single.data, {'programId': idProgramContoh, 'jenis': 'youtube'});
      expect(find.text('Bukti YouTube tersimpan'), findsOneWidget);
      await ketuk(tester, find.text('Tutup'));

      await _centang(tester, 'setuju-data');
      await _centang(tester, 'setuju-rekaman');
      await _centang(tester, 'setuju-kontrak');
      await ketuk(tester, find.byKey(const ValueKey('tombol-kirim')));
      expect(_payload(p).containsKey('bukti'), isFalse);
    });

    testWidgets('seminar daftar di tempat: bukti tidak diminta', (tester) async {
      final seminar = seminarContoh(timpa: {'sosmed': {..._sosmedSemua, 'wajib': {'peserta': ['instagram', 'youtube'], 'tentor': <String>[], 'fasilitator': <String>[]}}});
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableDaftarProgram, {'status': 'diterima'});
      final p = await _pasang(tester, program: seminar, fungsi: fungsi, sekarang: sekarangSeminar);
      expect(find.textContaining('Daftar di tempat.'), findsOneWidget);
      expect(find.text('Syarat media sosial'), findsNothing);
      await ketuk(tester, find.byKey(const ValueKey('tombol-kirim')));
      expect(_payload(p).containsKey('bukti'), isFalse);
    });

    testWidgets('seminar dalam periode biasa: bukti peserta diminta dan dikirim', (tester) async {
      final seminar = seminarBelumAbsen();
      final dengan = ProgramBimbel.dariMap(seminar.id, {
        ...seminar.keMap(),
        'jenis': 'seminar',
        'sosmed': {..._sosmedSemua, 'wajib': {'peserta': ['instagram'], 'tentor': <String>[], 'fasilitator': <String>[]}},
      });
      final p = await _pasang(tester, program: dengan, sekarang: dengan.aturan(PeranProgram.peserta).buka!.add(const Duration(hours: 1)));
      await ketuk(tester, find.byKey(const ValueKey('tombol-pilih-bukti-instagram')));
      await ketuk(tester, find.byKey(const ValueKey('tombol-kirim')));
      expect((_payload(p)['bukti'] as Map).keys, ['instagram']);
      expect(_payload(p).containsKey('foto'), isFalse);
    });
  });

  group('foto formal dari pendaftaran sebelumnya', () {
    testWidgets('dicentang: tanpa foto baru, payload memuat fotoDari; memilih foto baru membatalkan pilihan itu', (tester) async {
      final p = await _pasang(tester, program: programDaftar(), fotoLama: (programId: 'bimbel-2026', judul: 'Bimbel UTBK 2026'));
      expect(find.text('Pakai foto formal dari pendaftaran sebelumnya'), findsOneWidget);
      expect(find.text('Foto yang kamu unggah di Bimbel UTBK 2026.'), findsOneWidget);
      await _centang(tester, 'pakai-foto-lama');
      await _lengkapiPeserta(tester, foto: false);
      await ketuk(tester, find.byKey(const ValueKey('tombol-kirim')));
      expect(_payload(p)['fotoDari'], 'bimbel-2026');
      expect(_payload(p).containsKey('foto'), isFalse);
    });

    testWidgets('foto baru menggantikan fotoDari', (tester) async {
      final p = await _pasang(tester, program: programDaftar(), fotoLama: (programId: 'bimbel-2026', judul: ''));
      expect(find.text('Foto yang kamu unggah di program bimbel lain.'), findsOneWidget);
      await _centang(tester, 'pakai-foto-lama');
      await _lengkapiPeserta(tester);
      expect(tester.widget<CheckboxListTile>(find.byKey(const ValueKey('pakai-foto-lama'))).value, isFalse);
      await ketuk(tester, find.byKey(const ValueKey('tombol-kirim')));
      expect(_payload(p).containsKey('fotoDari'), isFalse);
      expect(_payload(p)['foto'], isNotNull);
    });

    testWidgets('tanpa pendaftaran lama: pilihan tidak tampil', (tester) async {
      await _pasang(tester, program: programDaftar());
      expect(find.text('Pakai foto formal dari pendaftaran sebelumnya'), findsNothing);
    });
  });
}
