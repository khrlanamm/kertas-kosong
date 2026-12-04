import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/bimbel/teks_persetujuan.dart';
import 'package:portal/data/model.dart' show Minat;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/util/bimbel/draf_form.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_daftar.dart';
import '../bantu/bantu_telusur.dart';

const String _pid = idProgramContoh;
const String _kasusDewasa = 'peserta dewasa tanpa wali, diterima berkelas';

/// Tunggu snackbar bawaan hilang supaya tidak menutupi tombol di bawah layar.
Future<void> _tutupSnack(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 6));
  await tester.pumpAndSettle();
}


Future<Pasangan> pasangForm(
  WidgetTester tester, {
  String peran = 'peserta',
  ProgramBimbel? program,
  PendaftarProgram? saya,
  DateTime? sekarang,
  FakeFungsiBimbel? fungsi,
  PenyimpanDrafMemori? draf,
  Override? pilihFoto,
  Override? perkecil,
  bool profilLengkap = true,
  String tanggalLahir = '2005-01-20',
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
}) async {
  final p = program ?? programDaftar();
  final repo = FakeRepoBimbel()
    ..isiProgram(p.id, p)
    ..isiPendaftarSaya(p.id, uidPesertaContoh, saya);
  final f = fungsi ?? (FakeFungsiBimbel()..atur(Kontrak.callableDaftarProgram, {'status': 'menunggu'}));
  return pasangDaftar(
    tester,
    lokasi: '/program/${p.id}/daftar/$peran',
    repo: repo,
    fungsi: f,
    pengguna: penggunaLengkap(tanggalLahir: tanggalLahir, tanpaIsi: !profilLengkap),
    sekarang: sekarang,
    draf: draf,
    tambahan: [pilihFoto ?? pilihFotoPalsu(pngKecil), perkecil ?? perkecilPalsu(jpegKecil)],
    lebar: lebar,
    tinggi: tinggi,
    skala: skala,
  );
}

Future<void> centang(WidgetTester tester, String kunci) async {
  final f = find.descendant(of: find.byKey(ValueKey(kunci)), matching: find.byType(Checkbox));
  await ketuk(tester, f);
}

Future<void> pilihFoto(WidgetTester tester) => ketuk(tester, find.byKey(const ValueKey('tombol-pilih-foto')));

Future<void> kirim(WidgetTester tester) => ketuk(tester, find.byKey(const ValueKey('tombol-kirim')));

String _isiKolom(WidgetTester tester, String kunci) => tester.widget<TextFormField>(find.byKey(ValueKey(kunci))).controller!.text;

Map<String, Object?> _payload(Pasangan p) => p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram).single.data;

Future<void> _lengkapiPeserta(WidgetTester tester, {bool foto = true, bool wali = false}) async {
  if (foto) await pilihFoto(tester);
  await isi(tester, 'isian-motivasi', motivasiSah);
  if (wali) {
    await isi(tester, 'isian-wali-nama', 'Aminah Contoh');
    await isi(tester, 'isian-wali-hp', '+62 812-9876-5432');
    await isi(tester, 'isian-wali-hubungan', 'Ibu');
  }
  await centang(tester, 'setuju-data');
  await centang(tester, 'setuju-rekaman');
  await centang(tester, 'setuju-kontrak');
  if (wali) {
    await centang(tester, 'setuju-wali-rekaman');
    await centang(tester, 'setuju-wali-foto');
  }
}

Future<void> _lengkapiStaf(WidgetTester tester, {List<String> mapel = const ['pk', 'pm']}) async {
  await pilihFoto(tester);
  await isi(tester, 'isian-kampus', 'Universitas Contoh');
  await isi(tester, 'isian-jurusan', 'Matematika');
  await isi(tester, 'isian-angkatan', '2023');
  for (final m in mapel) {
    await ketuk(tester, find.descendant(of: find.byKey(ValueKey('mapel-$m')), matching: find.byType(Checkbox)));
  }
  await isi(tester, 'isian-pengalaman', 'Pernah mengajar privat dua tahun.');
  await centang(tester, 'setuju-data');
  await centang(tester, 'setuju-rekaman');
  await centang(tester, 'setuju-tampil-tim');
  await centang(tester, 'setuju-kesanggupan');
}

void main() {
  setUpAll(siapkanLokal);

  group('peserta dewasa', () {
    testWidgets('isian dari profil, foto, surat, persetujuan, lalu payload sama dengan DataPeserta.keMap', (tester) async {
      final p = await pasangForm(tester);
      expect(find.text('Daftar sebagai Peserta'), findsOneWidget);
      // Profil lengkap: data akun diringkas di kartu "Data dari akun", bukan sebagai isian.
      expect(find.byKey(const ValueKey('ringkasan-akun')), findsOneWidget);
      expect(find.byKey(const ValueKey('isian-nama')), findsNothing);
      expect(find.text('Rani Contoh'), findsOneWidget);
      expect(find.text('SMA Contoh 1'), findsOneWidget);
      // Peserta dewasa: tanpa bagian wali.
      expect(find.byKey(const ValueKey('isian-wali-nama')), findsNothing);
      // Pertanyaan tambahan program contoh (tidak wajib).
      await isi(tester, 'isian-tambahan-asal', 'Dari teman');

      await _lengkapiPeserta(tester);
      await kirim(tester);

      final panggilan = p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram);
      expect(panggilan, hasLength(1));
      final harapan = DataPeserta(
        nama: 'Rani Contoh',
        sekolah: 'SMA Contoh 1',
        kelas: 'Kelas XII',
        kota: 'Kota Contoh',
        noHp: '081234567890',
        alamat: 'Jalan Contoh Nomor 1, Kota Contoh',
        minat: const [Minat('Universitas Contoh', 'Teknik Contoh')],
        tanggalLahir: '2005-01-20',
        eligibleSnbp: 'tidak',
        motivasi: motivasiSah.trim(),
        tambahan: const {'asal': 'Dari teman'},
        setuju: const PersetujuanPeserta(data: true, rekaman: true, kontrak: true, versi: Kontrak.versiKebijakan),
      );
      expect(panggilan.single.data['programId'], idProgramContoh);
      expect(panggilan.single.data['peran'], 'peserta');
      expect(panggilan.single.data['data'], harapan.keMap());
      expect(panggilan.single.data['foto'], {'tipe': 'image/jpeg', 'base64': base64Encode(jpegKecil)});
      // Kunci opsional yang kosong tidak ikut (server menolak null).
      expect((panggilan.single.data['data'] as Map).containsKey('wali'), isFalse);
      expect(((panggilan.single.data['data'] as Map)['setuju'] as Map).containsKey('waliRekaman'), isFalse);
      expect(((panggilan.single.data['data'] as Map)['setuju'] as Map)['versi'], TeksPersetujuan.versi);

      // Layar konfirmasi lalu ke beranda.
      expect(find.text('Pendaftaranmu terkirim'), findsOneWidget);
      expect(find.textContaining('menunggu ditinjau panitia'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tombol-lanjut')));
      await tester.pumpAndSettle();
      expect(p.lokasi, '/beranda');
      expect(tester.takeException(), isNull);
    });

    testWidgets('diterima langsung (seleksi otomatis): layar sukses menyebut diterima', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableDaftarProgram, {'status': 'diterima'});
      await pasangForm(tester, fungsi: fungsi, program: programDaftar(timpa: {'seleksi': 'otomatis'}));
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(find.text('Pendaftaranmu terkirim'), findsOneWidget);
      expect(find.textContaining('langsung diterima'), findsOneWidget);
    });

    testWidgets('nomor SNBP wajib bila eligible, dan nomor yang spasinya dibuang ikut terkirim', (tester) async {
      final p = await pasangForm(tester);
      await ketuk(tester, find.byKey(const ValueKey('tombol-ubah-ringkasan')));
      await ketuk(tester, find.text('Ya, saya eligible SNBP'));
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(find.byKey(const ValueKey('ringkasan-galat')), findsOneWidget);
      expect(find.textContaining('Isi nomor pendaftaran SNBP'), findsWidgets);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram), isEmpty);

      await isi(tester, 'isian-nomor-snbp', 'AB 123 45');
      await kirim(tester);
      final data = _payload(p)['data'] as Map;
      expect(data['eligibleSnbp'], 'ya');
      expect(data['nomorSnbp'], 'AB12345');
    });

    testWidgets('penghitung surat motivasi dan batas 100 karakter', (tester) async {
      await pasangForm(tester);
      expect(find.textContaining('0 karakter (minimal 100, maksimal 3000)'), findsOneWidget);
      await isi(tester, 'isian-motivasi', 'pendek');
      expect(find.textContaining('6 karakter'), findsOneWidget);
      await isi(tester, 'isian-motivasi', motivasiSah);
      expect(find.textContaining('Sudah cukup.'), findsOneWidget);
    });

    testWidgets('ringkasan galat: kolom kosong dan persetujuan wajib, tanpa panggilan ke server', (tester) async {
      final p = await pasangForm(tester, profilLengkap: false);
      await kirim(tester);
      expect(find.byKey(const ValueKey('ringkasan-galat')), findsOneWidget);
      expect(find.text('Foto formal belum diunggah.'), findsWidgets);
      expect(find.text('Nomor HP tidak valid.'), findsWidgets);
      expect(find.text('Alamat minimal 10 karakter.'), findsWidgets);
      expect(find.text('Kota wajib diisi.'), findsWidgets);
      expect(find.text('Surat motivasi minimal 100 karakter.'), findsWidgets);
      expect(find.text('Semua persetujuan wajib dicentang.'), findsWidgets);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram), isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('persetujuan wajib: semua isian benar tetapi satu centang kurang', (tester) async {
      final p = await pasangForm(tester);
      await pilihFoto(tester);
      await isi(tester, 'isian-motivasi', motivasiSah);
      await centang(tester, 'setuju-data');
      await centang(tester, 'setuju-rekaman');
      await kirim(tester);
      expect(find.byKey(const ValueKey('ringkasan-galat')), findsOneWidget);
      expect(find.text('Semua persetujuan wajib dicentang.'), findsWidgets);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram), isEmpty);
      await centang(tester, 'setuju-kontrak');
      await kirim(tester);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram), hasLength(1));
    });

    testWidgets('teks persetujuan menyebut siapa melihat apa, nama tampil, kebijakan privasi, dan versinya', (tester) async {
      await pasangForm(tester);
      expect(find.textContaining('semua akun yang masuk ke portal ini'), findsWidgets);
      expect(find.textContaining('hanya panitia'), findsWidgets);
      expect(find.textContaining('Foto formal dan tangkapan layar hanya bisa dilihat olehku dan panitia'), findsOneWidget);
      expect(find.byKey(const ValueKey('tautan-privasi')), findsOneWidget);
      expect(find.textContaining('kertas-kosong.web.app/privasi'), findsOneWidget);
      expect(find.textContaining('versi ${Kontrak.versiKebijakan}'), findsWidgets);
      // Mode singkat: nama depan dan inisial.
      expect(find.textContaining('"Rani C."'), findsOneWidget);
    });

    testWidgets('nama tampil mengikuti program.tampilNama (lengkap)', (tester) async {
      await pasangForm(tester, program: programDaftar(timpa: {'tampilNama': 'lengkap'}));
      expect(find.textContaining('"Rani Contoh" (nama lengkapku)'), findsOneWidget);
    });
  });

  group('peserta di bawah 18 tahun', () {
    testWidgets('wali dan persetujuan wali wajib; payload memuat wali dan waliRekaman/waliFoto', (tester) async {
      // Jam server 2027-02-01: lahir 2010-05-17 berusia 16.
      final p = await pasangForm(tester, tanggalLahir: '2010-05-17');
      expect(find.byKey(const ValueKey('isian-wali-nama')), findsOneWidget);
      expect(find.text('Persetujuan orang tua atau wali'), findsOneWidget);

      await _lengkapiPeserta(tester, foto: true);
      await kirim(tester);
      expect(find.byKey(const ValueKey('ringkasan-galat')), findsOneWidget);
      expect(find.textContaining('Nama orang tua atau wali wajib diisi untuk peserta di bawah 18 tahun.'), findsWidgets);
      expect(find.text('Hubungan dengan peserta wajib diisi.'), findsWidgets);
      expect(find.text('Persetujuan orang tua atau wali wajib untuk peserta di bawah 18 tahun.'), findsWidgets);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram), isEmpty);

      await isi(tester, 'isian-wali-nama', 'Aminah Contoh');
      await isi(tester, 'isian-wali-hp', '+62 812-9876-5432');
      await isi(tester, 'isian-wali-hubungan', 'Ibu');
      await centang(tester, 'setuju-wali-rekaman');
      await centang(tester, 'setuju-wali-foto');
      await kirim(tester);

      final data = _payload(p)['data'] as Map;
      final harapan = DataPeserta(
        nama: 'Rani Contoh',
        sekolah: 'SMA Contoh 1',
        kelas: 'Kelas XII',
        kota: 'Kota Contoh',
        noHp: '081234567890',
        alamat: 'Jalan Contoh Nomor 1, Kota Contoh',
        minat: const [Minat('Universitas Contoh', 'Teknik Contoh')],
        tanggalLahir: '2010-05-17',
        eligibleSnbp: 'tidak',
        wali: const DataWali(nama: 'Aminah Contoh', noHp: '081298765432', hubungan: 'Ibu'),
        motivasi: motivasiSah.trim(),
        setuju: const PersetujuanPeserta(data: true, rekaman: true, kontrak: true, versi: Kontrak.versiKebijakan, waliRekaman: true, waliFoto: true),
      );
      expect(data, harapan.keMap());
      expect((data['wali'] as Map)['noHp'], '081298765432');
      expect((data['setuju'] as Map)['waliRekaman'], isTrue);
    });

    testWidgets('tepat 18 tahun hari ini (tanggal UTC jam server): wali tidak diminta; sehari sebelumnya diminta', (tester) async {
      // Jam server 2027-02-01 05:00 UTC: lahir 2009-02-01 genap 18; lahir 2009-02-02 masih 17.
      await pasangForm(tester, tanggalLahir: '2009-02-01');
      expect(find.byKey(const ValueKey('isian-wali-nama')), findsNothing);
      await pasangForm(tester, tanggalLahir: '2009-02-02');
      expect(find.byKey(const ValueKey('isian-wali-nama')), findsOneWidget);
    });
  });

  group('tentor dan fasilitator', () {
    testWidgets('tentor: payload sama dengan DataStaf.keMap dan pilihan mapel dari program', (tester) async {
      final p = await pasangForm(tester, peran: 'tentor');
      expect(find.text('Daftar sebagai Tentor'), findsOneWidget);
      // Bagian peserta tidak ada.
      expect(find.byKey(const ValueKey('isian-motivasi')), findsNothing);
      expect(find.byKey(const ValueKey('setuju-kontrak')), findsNothing);
      // Mapel dari program (7 mapel UTBK).
      expect(find.text('Penalaran Umum'), findsOneWidget);
      expect(find.text('Penalaran Matematika'), findsOneWidget);

      await _lengkapiStaf(tester);
      await kirim(tester);

      final panggilan = p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram).single;
      expect(panggilan.data['peran'], 'tentor');
      expect(
        panggilan.data['data'],
        const DataStaf(
          peran: PeranProgram.tentor,
          nama: 'Rani Contoh',
          noHp: '081234567890',
          alamat: 'Jalan Contoh Nomor 1, Kota Contoh',
          kota: 'Kota Contoh',
          kampus: 'Universitas Contoh',
          jurusan: 'Matematika',
          angkatan: '2023',
          pilihanMapel: ['pk', 'pm'],
          pengalaman: 'Pernah mengajar privat dua tahun.',
          kesanggupan: true,
          setuju: PersetujuanStaf(data: true, rekaman: true, tampilTim: true, versi: Kontrak.versiKebijakan),
        ).keMap(),
      );
      expect(panggilan.data['foto'], {'tipe': 'image/jpeg', 'base64': base64Encode(jpegKecil)});
      expect(find.text('Pendaftaranmu terkirim'), findsOneWidget);
    });

    testWidgets('fasilitator: tampil di tim boleh tidak dicentang, pengalaman kosong tidak dikirim', (tester) async {
      final p = await pasangForm(tester, peran: 'fasilitator');
      expect(find.text('Daftar sebagai Fasilitator'), findsOneWidget);
      await pilihFoto(tester);
      await isi(tester, 'isian-kampus', 'Universitas Contoh');
      await isi(tester, 'isian-jurusan', 'Pendidikan');
      await isi(tester, 'isian-angkatan', '2022');
      await ketuk(tester, find.descendant(of: find.byKey(const ValueKey('mapel-pu')), matching: find.byType(Checkbox)));
      await centang(tester, 'setuju-data');
      await centang(tester, 'setuju-rekaman');
      await centang(tester, 'setuju-kesanggupan');
      await kirim(tester);

      final panggilan = p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram).single;
      expect(panggilan.data['peran'], 'fasilitator');
      final data = panggilan.data['data'] as Map;
      expect(data.containsKey('pengalaman'), isFalse);
      expect(data['pilihanMapel'], ['pu']);
      expect((data['setuju'] as Map)['tampilTim'], isFalse);
      expect(data['angkatan'], '2022');
    });

    testWidgets('mapel maksimal tiga, dan minimal satu', (tester) async {
      final p = await pasangForm(tester, peran: 'tentor');
      await _lengkapiStaf(tester, mapel: const ['pu', 'ppu', 'pbm']);
      final keempat = tester.widget<CheckboxListTile>(find.byKey(const ValueKey('mapel-pk')));
      expect(keempat.onChanged, isNull);
      expect(find.textContaining('Sudah 3 mapel'), findsOneWidget);
      // Lepas semua: galat.
      for (final m in ['pu', 'ppu', 'pbm']) {
        await ketuk(tester, find.descendant(of: find.byKey(ValueKey('mapel-$m')), matching: find.byType(Checkbox)));
      }
      await kirim(tester);
      expect(find.text('Pilih 1 sampai 3 mapel.'), findsWidgets);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram), isEmpty);
    });

    testWidgets('angkatan dan kesanggupan divalidasi seperti server', (tester) async {
      final p = await pasangForm(tester, peran: 'tentor');
      await _lengkapiStaf(tester);
      await isi(tester, 'isian-angkatan', '1999');
      await ketuk(tester, find.descendant(of: find.byKey(const ValueKey('setuju-kesanggupan')), matching: find.byType(Checkbox)));
      await kirim(tester);
      expect(find.text('Angkatan tidak valid. Isi tahun empat digit.'), findsWidgets);
      expect(find.text('Kesanggupan mengikuti program wajib dicentang.'), findsWidgets);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram), isEmpty);
    });

    testWidgets('teks persetujuan staf: rekaman wajah dan suara dapat dilihat semua akun', (tester) async {
      await pasangForm(tester, peran: 'tentor');
      expect(find.textContaining('Wajah dan suaraku bisa terlihat dan terdengar di rekaman'), findsOneWidget);
      expect(find.textContaining('semua akun yang masuk ke portal ini'), findsWidgets);
      expect(find.text('Tidak wajib.'), findsOneWidget);
    });
  });

  group('pertanyaan tambahan', () {
    ProgramBimbel programPertanyaan() => programDaftar(
      timpa: {
        'pendaftaran': {
          'peserta': {
            'info': '',
            'pertanyaan': [
              {'id': 'asal', 'label': 'Dari mana kamu tahu program ini?', 'wajib': true, 'maks': 20},
            ],
          },
        },
      },
    );

    testWidgets('pertanyaan wajib dan batas panjang jawaban', (tester) async {
      final p = await pasangForm(tester, program: programPertanyaan());
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(find.text('Pertanyaan "Dari mana kamu tahu program ini?" wajib dijawab.'), findsWidgets);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram), isEmpty);
      await isi(tester, 'isian-tambahan-asal', 'Dari teman sekolah');
      await kirim(tester);
      expect(((_payload(p)['data'] as Map)['tambahan'] as Map)['asal'], 'Dari teman sekolah');
    });
  });

  group('foto', () {
    testWidgets('berkas bukan gambar ditolak dengan pesan jelas', (tester) async {
      await pasangForm(tester, pilihFoto: pilihFotoPalsu(Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]), nama: 'catatan.txt'));
      await pilihFoto(tester);
      expect(find.text('Berkas harus berupa gambar JPEG, PNG, atau WebP.'), findsOneWidget);
      expect(find.byKey(const ValueKey('pratinjau-foto')), findsNothing);
    });

    testWidgets('dibatalkan: tidak ada galat dan tidak ada pratinjau', (tester) async {
      await pasangForm(tester, pilihFoto: pilihFotoPalsu(null));
      await pilihFoto(tester);
      expect(find.byKey(const ValueKey('galat-foto')), findsNothing);
      expect(find.byKey(const ValueKey('pratinjau-foto')), findsNothing);
    });

    testWidgets('pratinjau tampil, foto diperkecil sebelum dikirim, dan bisa dihapus', (tester) async {
      final p = await pasangForm(tester);
      await pilihFoto(tester);
      expect(find.byKey(const ValueKey('pratinjau-foto')), findsOneWidget);
      expect(find.text('foto-formal.png'), findsOneWidget);
      expect(find.text('Ganti foto'), findsOneWidget);
      await ketuk(tester, find.text('Hapus foto'));
      expect(find.byKey(const ValueKey('pratinjau-foto')), findsNothing);
      await pilihFoto(tester);
      await _lengkapiPeserta(tester, foto: false);
      await kirim(tester);
      final foto = _payload(p)['foto'] as Map;
      // Yang dikirim hasil pemerkecil, bukan berkas asli.
      expect(foto['base64'], base64Encode(jpegKecil));
      expect(foto['base64'], isNot(base64Encode(pngKecil)));
    });

    testWidgets('hasil di atas 1,5 MB tetap ditolak dengan pesan jelas', (tester) async {
      await pasangForm(tester, perkecil: perkecilPalsu(Uint8List(Kontrak.batasFotoMaksByte + 1)));
      await pilihFoto(tester);
      expect(find.textContaining('Foto masih terlalu besar (maksimal 1,5 MB)'), findsOneWidget);
      expect(find.byKey(const ValueKey('pratinjau-foto')), findsNothing);
    });

    testWidgets('di luar web pemilih bawaan tidak tersedia: pesan ramah, bukan galat', (tester) async {
      // Tanpa override pilihFotoProvider; pemasangan memakai pemilih palsu, jadi pasang manual.
      final repo = FakeRepoBimbel()
        ..isiProgram(_pid, programDaftar())
        ..isiPendaftarSaya(_pid, uidPesertaContoh, null);
      await pasangDaftar(tester, lokasi: '/program/$_pid/daftar/peserta', repo: repo, tambahan: const []);
      await pilihFoto(tester);
      expect(find.textContaining('Buka portal lewat browser'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('galat server', () {
    testWidgets('kuota penuh: pesan server, tombol ke program lain, formulir tetap bisa dikirim ulang', (tester) async {
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableDaftarProgram, const GalatBimbel(kode: 'failed-precondition', pesan: 'Kuota pendaftaran sudah penuh.'));
      final p = await pasangForm(tester, fungsi: fungsi);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(find.byKey(const ValueKey('galat-server')), findsOneWidget);
      expect(find.text('Kuota pendaftaran sudah penuh.'), findsWidgets);
      expect(find.text('Kirim pendaftaran'), findsOneWidget);
      await _tutupSnack(tester);
      p.repo.isiProgramTerbit([]);
      await ketuk(tester, find.text('Lihat program lain'));
      expect(p.lokasi, '/daftar');
    });

    testWidgets('masih terdaftar di program lain: tombol ke beranda', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..aturGalat(Kontrak.callableDaftarProgram, const GalatBimbel(kode: 'failed-precondition', pesan: 'Kamu masih terdaftar di program lain: Bimbel Lama.'));
      final p = await pasangForm(tester, fungsi: fungsi);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(find.text('Kamu masih terdaftar di program lain: Bimbel Lama.'), findsWidgets);
      await _tutupSnack(tester);
      await ketuk(tester, find.text('Ke beranda'));
      expect(p.lokasi, '/beranda');
    });

    testWidgets('galat jaringan: pesan ramah dari GalatBimbel', (tester) async {
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableDaftarProgram, TimeoutException('lambat'));
      await pasangForm(tester, fungsi: fungsi);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsWidgets);
    });

    testWidgets('tombol dinonaktifkan selama proses lalu layar sukses', (tester) async {
      final fungsi = FakeFungsiBimbel();
      final tahan = fungsi.tahan(Kontrak.callableDaftarProgram);
      await pasangForm(tester, fungsi: fungsi);
      await _lengkapiPeserta(tester);
      await tester.ensureVisible(find.byKey(const ValueKey('tombol-kirim')));
      await tester.tap(find.byKey(const ValueKey('tombol-kirim')));
      await tester.pump();
      expect(find.text('Mengirim'), findsOneWidget);
      final tombol = tester.widget<FilledButton>(find.byKey(const ValueKey('tombol-kirim')));
      expect(tombol.onPressed, isNull);
      expect(fungsi.panggilanUntuk(Kontrak.callableDaftarProgram), hasLength(1));
      tahan.complete({'status': 'menunggu'});
      await tester.pumpAndSettle();
      expect(find.text('Pendaftaranmu terkirim'), findsOneWidget);
      expect(fungsi.panggilanUntuk(Kontrak.callableDaftarProgram), hasLength(1));
    });
  });

  group('seminar', () {
    testWidgets('bentuk lama: tanpa foto, surat motivasi, dan persetujuan; payload tanpa foto', (tester) async {
      final seminar = seminarDaftar();
      final repo = FakeRepoBimbel()
        ..isiProgram(seminar.id, seminar)
        ..isiPendaftarSaya(seminar.id, uidPesertaContoh, null);
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableDaftarProgram, {'status': 'diterima'});
      final p = await pasangDaftar(tester, lokasi: '/program/${seminar.id}/daftar/peserta', repo: repo, fungsi: fungsi);
      expect(find.text('Daftar seminar'), findsWidgets);
      expect(find.byKey(const ValueKey('tombol-pilih-foto')), findsNothing);
      expect(find.byKey(const ValueKey('isian-motivasi')), findsNothing);
      expect(find.byKey(const ValueKey('setuju-data')), findsNothing);
      expect(find.byKey(const ValueKey('isian-tanggal-lahir-')), findsNothing);

      await kirim(tester);
      final panggilan = p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram).single;
      expect(panggilan.data['programId'], seminar.id);
      expect(panggilan.data['peran'], 'peserta');
      expect(panggilan.data.containsKey('foto'), isFalse);
      expect(panggilan.data['data'], {
        'nama': 'Rani Contoh',
        'sekolah': 'SMA Contoh 1',
        'kelas': 'Kelas XII',
        'kota': 'Kota Contoh',
        'noHp': '081234567890',
        'alamat': 'Jalan Contoh Nomor 1, Kota Contoh',
        'minat': [
          {'kampus': 'Universitas Contoh', 'jurusan': 'Teknik Contoh'},
        ],
      });
      expect(find.text('Pendaftaranmu terkirim'), findsOneWidget);
      expect(find.textContaining('Sampai jumpa di acara'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tombol-lanjut')));
      await tester.pumpAndSettle();
      expect(p.lokasi, '/program/${seminar.id}');
    });

    testWidgets('seminar divalidasi: sekolah, kelas, dan minat wajib', (tester) async {
      final seminar = seminarDaftar();
      final repo = FakeRepoBimbel()
        ..isiProgram(seminar.id, seminar)
        ..isiPendaftarSaya(seminar.id, uidPesertaContoh, null);
      final p = await pasangDaftar(tester, lokasi: '/program/${seminar.id}/daftar/peserta', repo: repo, pengguna: penggunaLengkap(tanpaIsi: true));
      await kirim(tester);
      expect(find.text('Asal sekolah wajib diisi.'), findsWidgets);
      expect(find.text('Kelas wajib diisi.'), findsWidgets);
      expect(find.text('Isi minimal satu pilihan jurusan dan kampus.'), findsOneWidget);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram), isEmpty);
    });

    testWidgets('seminar bukan untuk tentor', (tester) async {
      final seminar = seminarDaftar();
      final repo = FakeRepoBimbel()
        ..isiProgram(seminar.id, seminar)
        ..isiPendaftarSaya(seminar.id, uidPesertaContoh, null);
      await pasangDaftar(tester, lokasi: '/program/${seminar.id}/daftar/tentor', repo: repo);
      expect(find.text('Seminar hanya untuk peserta'), findsOneWidget);
      expect(find.byKey(const ValueKey('tombol-kirim')), findsNothing);
    });
  });

  group('mode ubah', () {
    testWidgets('judul, prefill dari pendaftaran, foto opsional, persetujuan diminta lagi, tombol Simpan perubahan', (tester) async {
      final saya = pendaftarContoh(nama: _kasusDewasa); // peserta dewasa, diterima, kelas A
      final p = await pasangForm(tester, saya: saya, profilLengkap: false);
      expect(find.text('Perbarui pendaftaran'), findsOneWidget);
      expect(find.text('Simpan perubahan'), findsOneWidget);
      expect(find.text('Foto formal (tidak wajib diganti)'), findsOneWidget);
      expect(find.text('Diterima'), findsOneWidget);
      // Data pendaftaran lama yang sah diringkas; tombol Ubah membukanya kembali menjadi isian.
      expect(find.byKey(const ValueKey('isian-nama')), findsNothing);
      await ketuk(tester, find.byKey(const ValueKey('tombol-ubah-ringkasan')));
      expect(find.byKey(const ValueKey('ringkasan-akun')), findsNothing);
      expect(_isiKolom(tester, 'isian-nama'), 'Siti Aminah');
      expect(_isiKolom(tester, 'isian-motivasi'), startsWith('Saya ingin belajar bersama'));
      expect(_isiKolom(tester, 'isian-tambahan-asal'), 'Dari teman');

      // Tanpa centang ulang: ditolak di klien.
      await kirim(tester);
      expect(find.text('Semua persetujuan wajib dicentang.'), findsWidgets);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram), isEmpty);

      await isi(tester, 'isian-kota', 'Kota Baru');
      await centang(tester, 'setuju-data');
      await centang(tester, 'setuju-rekaman');
      await centang(tester, 'setuju-kontrak');
      await kirim(tester);
      final panggilan = p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram).single;
      expect((panggilan.data['data'] as Map)['kota'], 'Kota Baru');
      expect(panggilan.data.containsKey('foto'), isFalse);
      expect(find.text('Perubahan tersimpan'), findsWidgets);
      expect(find.textContaining('Datamu sudah diperbarui'), findsOneWidget);
    });

    testWidgets('judul tetap "Perbarui" setelah pendaftaran baru terkirim dan data pendaftar berubah', (tester) async {
      final p = await pasangForm(tester);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      p.repo.isiPendaftarSaya(_pid, uidPesertaContoh, pendaftarContoh(nama: _kasusDewasa));
      await tester.pumpAndSettle();
      expect(find.text('Pendaftaranmu terkirim'), findsOneWidget);
      expect(find.text('Perubahan tersimpan'), findsNothing);
    });

    testWidgets('mengubah dengan foto baru mengirim foto', (tester) async {
      final p = await pasangForm(tester, saya: pendaftarContoh(nama: _kasusDewasa), profilLengkap: false);
      await pilihFoto(tester);
      await centang(tester, 'setuju-data');
      await centang(tester, 'setuju-rekaman');
      await centang(tester, 'setuju-kontrak');
      await kirim(tester);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram).single.data['foto'], isNotNull);
    });

    testWidgets('mengubah staf: DataStaf diisi dari pendaftaran', (tester) async {
      final saya = pendaftarContoh(nama: 'tentor menunggu');
      final p = await pasangForm(tester, peran: 'tentor', saya: saya, profilLengkap: false);
      expect(_isiKolom(tester, 'isian-kampus'), 'Universitas Contoh');
      expect(tester.widget<CheckboxListTile>(find.byKey(const ValueKey('mapel-pk'))).value, isTrue);
      expect(tester.widget<CheckboxListTile>(find.byKey(const ValueKey('mapel-pu'))).value, isFalse);
      await centang(tester, 'setuju-data');
      await centang(tester, 'setuju-rekaman');
      await centang(tester, 'setuju-kesanggupan');
      await kirim(tester);
      final data = p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram).single.data['data'] as Map;
      expect(data['pilihanMapel'], ['pk', 'pm']);
      expect(data['angkatan'], '2023');
    });

    testWidgets('ditolak: alasan tampil dan tidak ada tombol kirim', (tester) async {
      final ditolak = PendaftarProgram.dariMap(uidPesertaContoh, {
        ...kasusSah('pendaftar').first.data,
        'peran': 'peserta',
        'status': 'ditolak',
        'catatanAdmin': 'Berkas belum lengkap.',
      }, programIdInduk: _pid);
      await pasangForm(tester, saya: ditolak);
      expect(find.text('Tidak diterima'), findsOneWidget);
      expect(find.text('Catatan panitia: Berkas belum lengkap.'), findsOneWidget);
      expect(find.byKey(const ValueKey('tombol-kirim')), findsNothing);
      expect(find.byKey(const ValueKey('isian-nama')), findsNothing);
    });

    testWidgets('sudah mendaftar dengan peran lain: formulir tidak ditampilkan', (tester) async {
      await pasangForm(tester, saya: pendaftarContoh(nama: 'tentor menunggu'));
      expect(find.text('Kamu sudah mendaftar sebagai tentor'), findsOneWidget);
      expect(find.byKey(const ValueKey('tombol-kirim')), findsNothing);
    });
  });

  group('halangan', () {
    testWidgets('belum dibuka', (tester) async {
      await pasangForm(tester, sekarang: waktuSebelumBuka);
      expect(find.text('Pendaftaran peserta belum dibuka'), findsOneWidget);
      expect(find.byKey(const ValueKey('tombol-kirim')), findsNothing);
    });

    testWidgets('sudah ditutup (baru) dan data lama tidak bisa diubah', (tester) async {
      await pasangForm(tester, sekarang: waktuSesudahTutup);
      expect(find.text('Pendaftaran peserta sudah ditutup'), findsOneWidget);
      await pasangForm(tester, sekarang: waktuSesudahTutup, saya: pendaftarContoh(nama: _kasusDewasa));
      expect(find.textContaining('tidak bisa diubah lagi'), findsOneWidget);
    });

    testWidgets('kuota penuh bagi yang belum mendaftar', (tester) async {
      await pasangForm(tester, program: programDaftar(timpa: {'jumlahPendaftar': 200}));
      expect(find.text('Kuota pendaftaran sudah penuh.'), findsOneWidget);
      expect(find.byKey(const ValueKey('tombol-kirim')), findsNothing);
    });

    testWidgets('program selesai', (tester) async {
      await pasangForm(tester, program: programDaftar(timpa: {'status': 'selesai'}));
      expect(find.text('Pendaftaran sudah ditutup'), findsOneWidget);
    });

    testWidgets('program tidak ada, peran tidak dikenal, memuat, dan galat', (tester) async {
      final repo = FakeRepoBimbel()..isiProgram('prog-x', null);
      await pasangDaftar(tester, lokasi: '/program/prog-x/daftar/peserta', repo: repo);
      expect(find.text('Program tidak ditemukan'), findsOneWidget);

      await pasangDaftar(tester, lokasi: '/program/prog-x/daftar/dukun', repo: FakeRepoBimbel());
      expect(find.text('Peran tidak dikenal'), findsOneWidget);

      await pasangDaftar(tester, lokasi: '/program/prog-y/daftar/peserta', repo: FakeRepoBimbel(), tunggu: false);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Memuat formulir'), findsOneWidget);

      final gagal = FakeRepoBimbel()..gagal(KunciRepo.program('prog-z'), const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
      await pasangDaftar(tester, lokasi: '/program/prog-z/daftar/peserta', repo: gagal);
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
    });

    testWidgets('program draf yang ditolak rules dianggap tidak ada', (tester) async {
      final repo = FakeRepoBimbel()..gagal(KunciRepo.program('prog-d'), const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'));
      await pasangDaftar(tester, lokasi: '/program/prog-d/daftar/peserta', repo: repo);
      expect(find.text('Program tidak ditemukan'), findsOneWidget);
    });

    testWidgets('pendaftaran sendiri gagal dimuat: galat dengan Coba lagi', (tester) async {
      final repo = FakeRepoBimbel()
        ..isiProgram(_pid, programDaftar())
        ..gagal(KunciRepo.pendaftarSaya(_pid, uidPesertaContoh), const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
      await pasangDaftar(tester, lokasi: '/program/$_pid/daftar/peserta', repo: repo);
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
    });
  });

  group('draf', () {
    final kunci = kunciDrafForm(uid: uidPesertaContoh, programId: _pid, peran: 'peserta');

    testWidgets('draf teks dipulihkan, ditandai, dan bisa dihapus', (tester) async {
      final draf = PenyimpanDrafMemori({
        kunci: jsonEncode({
          'v': 1,
          'teks': {'nama': 'Nama Dari Draf', 'motivasi': 'Draf surat motivasi'},
          'minat': [
            {'kampus': 'UNAIR', 'jurusan': 'Kedokteran'},
          ],
          'tambahan': {'asal': 'Instagram'},
          'pilih': {'kelasSekolah': 'Kelas XI', 'tanggalLahir': '2006-03-04', 'eligible': 'ya'},
        }),
      });
      await pasangForm(tester, draf: draf);
      // Kolom yang diubah draf tidak diringkas sebagai data akun: tampil sebagai isian berisi nilai draf.
      expect(_isiKolom(tester, 'isian-nama'), 'Nama Dari Draf');
      expect(_isiKolom(tester, 'isian-motivasi'), 'Draf surat motivasi');
      expect(_isiKolom(tester, 'isian-minat-kampus-0'), 'UNAIR');
      expect(_isiKolom(tester, 'isian-tambahan-asal'), 'Instagram');
      expect(find.byKey(const ValueKey('isian-nomor-snbp')), findsOneWidget); // eligible 'ya' dipulihkan
      expect(find.byKey(const ValueKey('banner-draf')), findsOneWidget);
      await ketuk(tester, find.text('Hapus draf'));
      expect(find.byKey(const ValueKey('banner-draf')), findsNothing);
      expect(draf.isi.containsKey(kunci), isFalse);
    });

    testWidgets('mengetik menyimpan draf teks tanpa foto dan tanpa persetujuan; berhasil kirim menghapusnya', (tester) async {
      final draf = PenyimpanDrafMemori();
      await pasangForm(tester, draf: draf);
      expect(draf.isi, isEmpty);
      await isi(tester, 'isian-motivasi', 'Draf yang sedang kuketik');
      final tersimpan = jsonDecode(draf.isi[kunci]!) as Map;
      expect((tersimpan['teks'] as Map)['motivasi'], 'Draf yang sedang kuketik');
      final mentah = draf.isi[kunci]!;
      expect(mentah.contains('base64'), isFalse);
      expect(mentah.contains('setuju'), isFalse);
      expect(mentah.contains('foto'), isFalse);

      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(find.text('Pendaftaranmu terkirim'), findsOneWidget);
      expect(draf.isi.containsKey(kunci), isFalse);
    });

    testWidgets('draf dengan tanggal lahir di bawah 18 memunculkan bagian wali', (tester) async {
      final draf = PenyimpanDrafMemori({
        kunci: jsonEncode({
          'v': 1,
          'pilih': {'tanggalLahir': '2011-01-01'},
        }),
      });
      await pasangForm(tester, draf: draf);
      expect(find.byKey(const ValueKey('isian-wali-nama')), findsOneWidget);
      expect(find.byKey(const ValueKey('setuju-wali-foto')), findsOneWidget);
    });

    testWidgets('draf rusak diabaikan tanpa galat', (tester) async {
      await pasangForm(tester, draf: PenyimpanDrafMemori({kunci: '{bukan json'}));
      expect(find.descendant(of: find.byKey(const ValueKey('ringkasan-akun')), matching: find.text('Rani Contoh')), findsOneWidget);
      expect(find.byKey(const ValueKey('banner-draf')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('draf peran lain tidak dipakai', (tester) async {
      final draf = PenyimpanDrafMemori({kunciDrafForm(uid: uidPesertaContoh, programId: _pid, peran: 'tentor'): jsonEncode({'v': 1, 'teks': {'nama': 'Orang Lain'}})});
      await pasangForm(tester, draf: draf);
      expect(find.descendant(of: find.byKey(const ValueKey('ringkasan-akun')), matching: find.text('Rani Contoh')), findsOneWidget);
    });
  });

  group('ukuran layar dan skala teks', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        final nama = '${lebar.toInt()}x${tinggi.toInt()} skala $skala';
        testWidgets('peserta di bawah 18 dengan galat: $nama', (tester) async {
          await pasangForm(tester, tanggalLahir: '2010-05-17', lebar: lebar, tinggi: tinggi, skala: skala, profilLengkap: false);
          await kirim(tester);
          expect(find.byKey(const ValueKey('ringkasan-galat')), findsOneWidget);
          // Telusuri seluruh formulir bertahap: tiap bagian dan pesan galatnya sampai tombol kirim di paling bawah.
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Bimbel UTBK Angkatan Contoh',
            'Foto formal belum diunggah.',
            'Data diri',
            'Nomor HP tidak valid.',
            'Sekolah dan minat',
            'Asal sekolah wajib diisi.',
            'Data pelengkap bimbel',
            'Orang tua atau wali',
            'Nama orang tua atau wali wajib diisi untuk peserta di bawah 18 tahun.',
            'Surat motivasi',
            'Persetujuan',
            'Kirim pendaftaran',
          ]));
        });
        testWidgets('tentor dengan galat dan foto: $nama', (tester) async {
          await pasangForm(tester, peran: 'tentor', lebar: lebar, tinggi: tinggi, skala: skala);
          await pilihFoto(tester);
          await kirim(tester);
          expect(find.byKey(const ValueKey('ringkasan-galat')), findsOneWidget);
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Bimbel UTBK Angkatan Contoh',
            'foto-formal.png',
            'Data diri',
            'Kuliah',
            'Kampus wajib diisi.',
            'Mapel yang kamu pilih',
            'Penalaran Umum',
            'Penalaran Matematika',
            'Pilih 1 sampai 3 mapel.',
            'Persetujuan',
            'Kirim pendaftaran',
          ]));
        });
        testWidgets('mode ubah, halangan, dan seminar: $nama', (tester) async {
          await pasangForm(tester, saya: pendaftarContoh(nama: _kasusDewasa), lebar: lebar, tinggi: tinggi, skala: skala);
          final a = await telusuriSemua(tester);
          expect(a.teks, containsAll([
            'Bimbel UTBK Angkatan Contoh',
            'Diterima',
            'Kamu diterima di Kelas A.',
            'Foto formal (tidak wajib diganti)',
            'Data diri',
            // Sekolah dan data pelengkap yang sah diringkas di kartu "Data dari akun".
            'Data dari akun',
            'Ubah',
            'Surat motivasi',
            'Pertanyaan dari panitia',
            'Persetujuan',
            'Simpan perubahan',
          ]));
          await pasangForm(tester, sekarang: waktuSebelumBuka, lebar: lebar, tinggi: tinggi, skala: skala);
          final b = await telusuriSemua(tester);
          expect(b.teks, containsAll([
            'Pendaftaran peserta belum dibuka',
            'Pendaftaran dibuka 5 Jan 2027, 08.00 WIB.',
            'Lihat program lain',
          ]));
          final seminar = seminarDaftar();
          final repo = FakeRepoBimbel()
            ..isiProgram(seminar.id, seminar)
            ..isiPendaftarSaya(seminar.id, uidPesertaContoh, null);
          await pasangDaftar(tester, lokasi: '/program/${seminar.id}/daftar/peserta', repo: repo, lebar: lebar, tinggi: tinggi, skala: skala);
          final c = await telusuriSemua(tester);
          // Profil lengkap: sekolah dan minat ikut diringkas di kartu "Data dari akun".
          expect(c.teks, containsAll([
            'Seminar Contoh',
            'Data diri',
            'Data dari akun',
            'Nama lengkap',
            'Minat jurusan dan kampus',
            'Daftar seminar',
          ]));
          expect(c.ada('Surat motivasi'), isFalse, reason: 'seminar tidak meminta surat motivasi');
        });
      }
    }
  });
}
