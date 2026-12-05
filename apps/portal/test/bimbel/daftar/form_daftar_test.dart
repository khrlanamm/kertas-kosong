import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/bimbel/teks_persetujuan.dart';
import 'package:portal/data/model.dart' show Minat, Pengguna, Wali;
import 'package:portal/halaman/bimbel/daftar/form/kolom.dart' show KotakSetuju;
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

/// Pasang formulir [peran] program contoh. [pengguna] menggantikan profil bawaan ([penggunaLengkap] dengan [tanggalLahir],
/// atau tanpa isi bila [profilLengkap] false). [fotoAkun] = jawaban `ambilFoto` aksi `akun` (bawaan: foto ada).
Future<Pasangan> pasangForm(
  WidgetTester tester, {
  String peran = 'peserta',
  ProgramBimbel? program,
  PendaftarProgram? saya,
  DateTime? sekarang,
  FakeFungsiBimbel? fungsi,
  PenyimpanDrafMemori? draf,
  Pengguna? pengguna,
  Stream<Pengguna?>? aliranPengguna,
  Map<String, Object?>? fotoAkun,
  bool profilLengkap = true,
  String tanggalLahir = '2005-01-20',
  String? ke,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
}) async {
  final p = program ?? programDaftar();
  final repo = FakeRepoBimbel()
    ..isiProgram(p.id, p)
    ..isiPendaftarSaya(p.id, uidPesertaContoh, saya);
  final f = fungsi ?? (FakeFungsiBimbel()..atur(Kontrak.callableDaftarProgram, {'status': 'menunggu'}));
  if (fotoAkun != null) f.atur(Kontrak.callableAmbilFoto, fotoAkun, aksi: Kontrak.aksiAmbilFotoAkun);
  return pasangDaftar(
    tester,
    lokasi: '/program/${p.id}/daftar/$peran${ke == null ? '' : '?ke=${Uri.encodeQueryComponent(ke)}'}',
    repo: repo,
    fungsi: f,
    pengguna: pengguna ?? penggunaLengkap(tanggalLahir: tanggalLahir, tanpaIsi: !profilLengkap),
    aliranPengguna: aliranPengguna,
    sekarang: sekarang,
    draf: draf,
    lebar: lebar,
    tinggi: tinggi,
    skala: skala,
  );
}

Future<void> centang(WidgetTester tester, String kunci) async {
  final f = find.descendant(of: find.byKey(ValueKey(kunci)), matching: find.byType(Checkbox));
  await ketuk(tester, f);
}

Future<void> kirim(WidgetTester tester) => ketuk(tester, find.byKey(const ValueKey('tombol-kirim')));

String _isiKolom(WidgetTester tester, String kunci) => tester.widget<TextFormField>(find.byKey(ValueKey(kunci))).controller!.text;

Map<String, Object?> _payload(Pasangan p) => p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram).single.data;

/// Baris data akun [kolom] (nama enum `KolomAkun`) di kartu "Data dari akun".
Finder _barisAkun(String kolom) => find.byKey(ValueKey('akun-$kolom'));

Future<void> _lengkapiPeserta(WidgetTester tester, {bool wali = false}) async {
  await isi(tester, 'isian-motivasi', motivasiSah);
  await centang(tester, 'setuju-data');
  await centang(tester, 'setuju-rekaman');
  await centang(tester, 'setuju-kontrak');
  if (wali) {
    await centang(tester, 'setuju-wali-rekaman');
    await centang(tester, 'setuju-wali-foto');
  }
}

Future<void> _lengkapiStaf(WidgetTester tester, {List<String> mapel = const ['pk', 'pm']}) async {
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

DataPeserta _harapanDewasa({Map<String, String> tambahan = const {}}) => DataPeserta(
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
  tambahan: tambahan,
  setuju: const PersetujuanPeserta(data: true, rekaman: true, kontrak: true, versi: Kontrak.versiKebijakan),
);

void main() {
  setUpAll(siapkanLokal);

  group('peserta dewasa', () {
    testWidgets('data akun dari profil hanya dibaca, surat, persetujuan, lalu payload DataPeserta.keMap tanpa foto', (tester) async {
      final p = await pasangForm(tester);
      expect(find.text('Daftar sebagai Peserta'), findsOneWidget);
      // Data akun tampil di kartu "Data dari akun", bukan sebagai isian.
      final kartu = find.byKey(const ValueKey('ringkasan-akun'));
      expect(kartu, findsOneWidget);
      expect(find.text('Data dari akun'), findsWidgets);
      expect(find.text('Ubah di profil'), findsOneWidget);
      expect(find.descendant(of: kartu, matching: find.byType(TextField)), findsNothing);
      expect(find.byKey(const ValueKey('isian-nama')), findsNothing);
      expect(find.descendant(of: kartu, matching: find.text('Rani Contoh')), findsOneWidget);
      expect(find.descendant(of: kartu, matching: find.text('SMA Contoh 1')), findsOneWidget);
      // Email dari akun masuk (Firebase Auth), bukan isian.
      expect(find.descendant(of: kartu, matching: find.text('palsu@contoh.id')), findsOneWidget);
      // Foto formal di profil: pratinjau kecil, tanpa pemilih foto di formulir.
      expect(find.byKey(const ValueKey('pratinjau-foto-akun')), findsOneWidget);
      expect(find.byKey(const ValueKey('tombol-pilih-foto')), findsNothing);
      // Profil lengkap dan sah: tidak ada ajakan melengkapi profil.
      expect(find.text('Lengkapi di profil'), findsNothing);
      // Peserta dewasa: tanpa baris wali.
      expect(_barisAkun('namaWali'), findsNothing);
      // Pertanyaan tambahan program contoh (tidak wajib).
      await isi(tester, 'isian-tambahan-asal', 'Dari teman');

      await _lengkapiPeserta(tester);
      await kirim(tester);

      final panggilan = p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram);
      expect(panggilan, hasLength(1));
      expect(panggilan.single.data['programId'], idProgramContoh);
      expect(panggilan.single.data['peran'], 'peserta');
      expect(panggilan.single.data['data'], _harapanDewasa(tambahan: const {'asal': 'Dari teman'}).keMap());
      // Foto formal tidak dikirim formulir: server memakai foto di profil.
      expect(panggilan.single.data.containsKey('foto'), isFalse);
      expect(panggilan.single.data.containsKey('fotoDari'), isFalse);
      // Kunci opsional yang kosong tidak ikut (server menolak null).
      expect((panggilan.single.data['data'] as Map).containsKey('wali'), isFalse);
      expect(((panggilan.single.data['data'] as Map)['setuju'] as Map).containsKey('waliRekaman'), isFalse);
      expect(((panggilan.single.data['data'] as Map)['setuju'] as Map)['versi'], TeksPersetujuan.versi);
      // Foto formal di profil dimuat sekali.
      expect(p.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoAkun), hasLength(1));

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

    testWidgets('nomor SNBP dari profil: eligible tanpa nomor menghalangi; nomor dikirim tanpa spasi', (tester) async {
      final a = await pasangForm(tester, pengguna: penggunaLengkap(eligibleSnbp: 'ya'));
      expect(_barisAkun('nomorSnbp'), findsOneWidget);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(find.byKey(const ValueKey('ringkasan-galat')), findsOneWidget);
      expect(find.text('Nomor pendaftaran SNBP belum diisi di profil.'), findsWidgets);
      expect(find.text('Lengkapi di profil'), findsOneWidget);
      expect(a.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram), isEmpty);

      final b = await pasangForm(tester, pengguna: penggunaLengkap(eligibleSnbp: 'ya', nomorSnbp: 'AB 123 45'));
      await _lengkapiPeserta(tester);
      await kirim(tester);
      final data = _payload(b)['data'] as Map;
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

    testWidgets('profil belum lengkap: tiap kolom kosong menghalangi dengan "<Label> belum diisi di profil."', (tester) async {
      final p = await pasangForm(tester, profilLengkap: false);
      // Sebelum mengirim pun kartu sudah menandai dan menawarkan "Lengkapi di profil".
      expect(find.byKey(const ValueKey('akun-belum-lengkap')), findsOneWidget);
      expect(find.text('Lengkapi di profil'), findsOneWidget);
      expect(find.text('Belum diisi'), findsWidgets);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(find.byKey(const ValueKey('ringkasan-galat')), findsOneWidget);
      for (final pesan in [
        'Nomor HP/WhatsApp belum diisi di profil.',
        'Alamat lengkap belum diisi di profil.',
        'Kota/kabupaten belum diisi di profil.',
        'Asal sekolah belum diisi di profil.',
        'Kelas belum diisi di profil.',
        'Minat jurusan dan kampus belum diisi di profil.',
        'Status eligible SNBP belum diisi di profil.',
      ]) {
        expect(find.text(pesan), findsWidgets, reason: pesan);
      }
      expect(p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram), isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('kolom akun tidak sah: pesan validator yang sama dengan formulir lama dan Profil', (tester) async {
      final p = await pasangForm(tester, pengguna: penggunaLengkap(noHp: '12345', alamat: 'Jl. A'));
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(find.text('Nomor HP tidak valid.'), findsWidgets);
      expect(find.text('Alamat minimal 10 karakter.'), findsWidgets);
      expect(find.text('Lengkapi di profil'), findsOneWidget);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram), isEmpty);
    });

    testWidgets('ringkasan galat: baris data akun membawa ke kartu Data dari akun', (tester) async {
      await pasangForm(tester, pengguna: penggunaLengkap(kota: ''));
      await _lengkapiPeserta(tester);
      await kirim(tester);
      final baris = find.descendant(of: find.byKey(const ValueKey('ringkasan-galat')), matching: find.text('Kota/kabupaten belum diisi di profil.'));
      expect(baris, findsOneWidget);
      await ketuk(tester, baris);
      // Kartu data akun (paling atas) kembali terlihat.
      expect(tester.getTopLeft(find.byKey(const ValueKey('tombol-ubah-profil'))).dy, lessThan(844));
      expect(tester.getTopLeft(find.byKey(const ValueKey('tombol-ubah-profil'))).dy, greaterThanOrEqualTo(0));
    });

    testWidgets('persetujuan wajib: semua isian benar tetapi satu centang kurang', (tester) async {
      final p = await pasangForm(tester);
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
      // Mode singkat: nama depan dan inisial dari nama di profil.
      expect(find.textContaining('"Rani C."'), findsOneWidget);
    });

    testWidgets('nama tampil mengikuti program.tampilNama (lengkap)', (tester) async {
      await pasangForm(tester, program: programDaftar(timpa: {'tampilNama': 'lengkap'}));
      expect(find.textContaining('"Rani Contoh" (nama lengkapku)'), findsOneWidget);
    });
  });

  group('Ubah di profil', () {
    testWidgets('membuka /profil dengan ke = formulir ini beserta query, lalu kembali ke formulir dengan isian utuh', (tester) async {
      final p = await pasangForm(tester, ke: '/beranda');
      await isi(tester, 'isian-motivasi', 'Surat yang belum selesai');
      await centang(tester, 'setuju-data');
      await ketuk(tester, find.text('Ubah di profil'));
      expect(p.lokasi, '/profil');
      expect(find.text('Profil palsu ke=${Uri(path: '/program/$_pid/daftar/peserta', queryParameters: {'ke': '/beranda'})}'), findsOneWidget);

      await ketuk(tester, find.text('Kembali palsu'));
      expect(p.lokasi, '/program/$_pid/daftar/peserta');
      expect(_isiKolom(tester, 'isian-motivasi'), 'Surat yang belum selesai');
      expect(tester.widget<KotakSetuju>(find.byKey(const ValueKey('setuju-data'))).nilai, isTrue);
    });

    testWidgets('Lengkapi di profil membuka /profil dengan ke = formulir ini', (tester) async {
      final p = await pasangForm(tester, profilLengkap: false);
      await ketuk(tester, find.text('Lengkapi di profil'));
      expect(p.lokasi, '/profil');
      expect(find.text('Profil palsu ke=/program/$_pid/daftar/peserta'), findsOneWidget);
    });

    testWidgets('data akun mengikuti profil terbaru tanpa membuka ulang formulir, lalu nilainya yang terkirim', (tester) async {
      final profil = StreamController<Pengguna?>();
      addTearDown(profil.close);
      profil.add(penggunaLengkap(kota: ''));
      final p = await pasangForm(tester, aliranPengguna: profil.stream);
      expect(find.text('Kota/kabupaten belum diisi di profil.'), findsOneWidget);

      // Profil disimpan (mis. di halaman Profil): kartu langsung memakai nilai baru.
      profil.add(penggunaLengkap(kota: 'Kota Baru', noHp: '+62 812-1111-2222'));
      await tester.pumpAndSettle();
      expect(find.text('Kota/kabupaten belum diisi di profil.'), findsNothing);
      expect(find.text('Lengkapi di profil'), findsNothing);
      expect(find.descendant(of: _barisAkun('kota'), matching: find.text('Kota Baru')), findsOneWidget);

      await _lengkapiPeserta(tester);
      await kirim(tester);
      final data = _payload(p)['data'] as Map;
      expect(data['kota'], 'Kota Baru');
      expect(data['noHp'], '081211112222');
    });
  });

  group('foto formal di profil', () {
    testWidgets('belum ada tetapi ada foto pendaftaran sebelumnya: keterangan, dan pendaftaran tetap bisa dikirim', (tester) async {
      final p = await pasangForm(tester, fotoAkun: fotoAkunBisaAdopsi);
      expect(find.text('Foto formal dari pendaftaran sebelumnya akan dipakai dan disimpan di profil.'), findsOneWidget);
      expect(find.byKey(const ValueKey('pratinjau-foto-akun')), findsNothing);
      expect(find.text('Lengkapi di profil'), findsNothing);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      final data = _payload(p);
      expect(data.containsKey('foto'), isFalse);
      expect(data.containsKey('fotoDari'), isFalse);
      expect(find.text('Pendaftaranmu terkirim'), findsOneWidget);
    });

    testWidgets('belum ada sama sekali: menghalangi dengan "Foto formal belum ada di profil." dan Lengkapi di profil', (tester) async {
      final p = await pasangForm(tester, fotoAkun: fotoAkunKosong);
      expect(find.byKey(const ValueKey('galat-foto-akun')), findsOneWidget);
      expect(find.text('Lengkapi di profil'), findsOneWidget);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(find.descendant(of: find.byKey(const ValueKey('ringkasan-galat')), matching: find.text('Foto formal belum ada di profil.')), findsOneWidget);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram), isEmpty);
    });

    testWidgets('gagal dimuat: tidak menghalangi, dan Coba lagi memuat ulang', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..atur(Kontrak.callableDaftarProgram, {'status': 'menunggu'})
        ..aturGalat(Kontrak.callableAmbilFoto, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau), aksi: Kontrak.aksiAmbilFotoAkun);
      final p = await pasangForm(tester, fungsi: fungsi);
      expect(find.byKey(const ValueKey('foto-akun-gagal')), findsOneWidget);
      expect(find.text('Lengkapi di profil'), findsNothing);

      fungsi.atur(Kontrak.callableAmbilFoto, fotoAkunAda, aksi: Kontrak.aksiAmbilFotoAkun);
      await ketuk(tester, find.byKey(const ValueKey('coba-lagi-foto-akun')));
      expect(find.byKey(const ValueKey('pratinjau-foto-akun')), findsOneWidget);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoAkun), hasLength(2));
    });

    testWidgets('gagal dimuat tetap boleh mengirim; galat server ditampilkan seperti biasa', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..aturGalat(Kontrak.callableAmbilFoto, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau), aksi: Kontrak.aksiAmbilFotoAkun)
        ..aturGalat(Kontrak.callableDaftarProgram, const GalatBimbel(kode: 'failed-precondition', pesan: 'Foto formal belum ada di profil.'));
      final p = await pasangForm(tester, fungsi: fungsi);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram), hasLength(1));
      expect(find.byKey(const ValueKey('galat-server')), findsOneWidget);
    });
  });

  group('peserta di bawah 18 tahun', () {
    testWidgets('wali dari profil dan persetujuan wali wajib; payload memuat wali dan waliRekaman/waliFoto', (tester) async {
      // Jam server 2027-02-01: lahir 2010-05-17 berusia 16.
      final a = await pasangForm(tester, tanggalLahir: '2010-05-17');
      expect(_barisAkun('namaWali'), findsOneWidget);
      expect(find.text('Persetujuan orang tua atau wali'), findsOneWidget);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(find.byKey(const ValueKey('ringkasan-galat')), findsOneWidget);
      expect(find.text('Nama orang tua atau wali belum diisi di profil.'), findsWidgets);
      expect(find.text('Nomor HP orang tua atau wali belum diisi di profil.'), findsWidgets);
      expect(find.text('Hubungan wali dengan kamu belum diisi di profil.'), findsWidgets);
      expect(find.text('Persetujuan orang tua atau wali wajib untuk peserta di bawah 18 tahun.'), findsWidgets);
      expect(a.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram), isEmpty);

      final b = await pasangForm(
        tester,
        pengguna: penggunaLengkap(tanggalLahir: '2010-05-17', wali: const Wali('Aminah Contoh', '+62 812-9876-5432', 'Ibu')),
      );
      await _lengkapiPeserta(tester, wali: true);
      await kirim(tester);
      final data = _payload(b)['data'] as Map;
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

    testWidgets('wali di profil yang tidak sah memakai pesan validator yang sama', (tester) async {
      await pasangForm(tester, pengguna: penggunaLengkap(tanggalLahir: '2010-05-17', wali: const Wali('Aminah', '123', 'Ibu')));
      await _lengkapiPeserta(tester, wali: true);
      await kirim(tester);
      expect(find.text('Nomor HP orang tua atau wali tidak valid. Gunakan format 08xxxxxxxxxx.'), findsWidgets);
    });

    testWidgets('tepat 18 tahun hari ini (tanggal UTC jam server): wali tidak diminta; sehari sebelumnya diminta', (tester) async {
      // Jam server 2027-02-01 05:00 UTC: lahir 2009-02-01 genap 18; lahir 2009-02-02 masih 17.
      await pasangForm(tester, tanggalLahir: '2009-02-01');
      expect(_barisAkun('namaWali'), findsNothing);
      await pasangForm(tester, tanggalLahir: '2009-02-02');
      expect(_barisAkun('namaWali'), findsOneWidget);
    });
  });

  group('tentor dan fasilitator', () {
    testWidgets('tentor: payload sama dengan DataStaf.keMap, data akun dari profil, tanpa foto', (tester) async {
      final p = await pasangForm(tester, peran: 'tentor');
      expect(find.text('Daftar sebagai Tentor'), findsOneWidget);
      // Bagian dan baris akun khusus peserta tidak ada.
      expect(find.byKey(const ValueKey('isian-motivasi')), findsNothing);
      expect(find.byKey(const ValueKey('setuju-kontrak')), findsNothing);
      expect(_barisAkun('sekolah'), findsNothing);
      expect(_barisAkun('tanggalLahir'), findsNothing);
      expect(_barisAkun('alamat'), findsOneWidget);
      expect(find.byKey(const ValueKey('pratinjau-foto-akun')), findsOneWidget);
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
      expect(panggilan.data.containsKey('foto'), isFalse);
      expect(panggilan.data.containsKey('fotoDari'), isFalse);
      expect(find.text('Pendaftaranmu terkirim'), findsOneWidget);
    });

    testWidgets('tentor tanpa sekolah dan minat di profil tetap bisa mendaftar (kolom itu tidak dipakai staf)', (tester) async {
      final p = await pasangForm(
        tester,
        peran: 'tentor',
        pengguna: penggunaLengkap(tanpaIsi: true, noHp: '081234567890', alamat: 'Jalan Contoh Nomor 1, Kota Contoh', kota: 'Kota Contoh'),
      );
      expect(find.text('Lengkapi di profil'), findsNothing);
      await _lengkapiStaf(tester);
      await kirim(tester);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram), hasLength(1));
    });

    testWidgets('fasilitator: tampil di tim boleh tidak dicentang, pengalaman kosong tidak dikirim', (tester) async {
      final p = await pasangForm(tester, peran: 'fasilitator');
      expect(find.text('Daftar sebagai Fasilitator'), findsOneWidget);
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
    testWidgets('bentuk lama: tanpa foto, surat motivasi, dan persetujuan; data akun dari profil', (tester) async {
      final seminar = seminarDaftar();
      final repo = FakeRepoBimbel()
        ..isiProgram(seminar.id, seminar)
        ..isiPendaftarSaya(seminar.id, uidPesertaContoh, null);
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableDaftarProgram, {'status': 'diterima'});
      final p = await pasangDaftar(tester, lokasi: '/program/${seminar.id}/daftar/peserta', repo: repo, fungsi: fungsi);
      expect(find.text('Daftar seminar'), findsWidgets);
      expect(find.text('Data dari akun'), findsWidgets);
      expect(find.text('Foto formal'), findsNothing);
      expect(find.byKey(const ValueKey('isian-motivasi')), findsNothing);
      expect(find.byKey(const ValueKey('setuju-data')), findsNothing);
      expect(_barisAkun('tanggalLahir'), findsNothing);
      // Seminar tidak memuat foto formal sama sekali.
      expect(p.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto), isEmpty);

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

    testWidgets('seminar divalidasi: sekolah, kelas, dan minat wajib di profil; alamat memakai batas seminar', (tester) async {
      final seminar = seminarDaftar();
      final repo = FakeRepoBimbel()
        ..isiProgram(seminar.id, seminar)
        ..isiPendaftarSaya(seminar.id, uidPesertaContoh, null);
      final p = await pasangDaftar(
        tester,
        lokasi: '/program/${seminar.id}/daftar/peserta',
        repo: repo,
        pengguna: penggunaLengkap(tanpaIsi: true, noHp: '081234567890', alamat: 'Gg. Mawar', kota: 'Kota Contoh'),
      );
      await kirim(tester);
      expect(find.text('Asal sekolah belum diisi di profil.'), findsWidgets);
      expect(find.text('Kelas belum diisi di profil.'), findsWidgets);
      expect(find.text('Minat jurusan dan kampus belum diisi di profil.'), findsWidgets);
      // Alamat 9 karakter cukup untuk seminar (minimal 5).
      expect(find.text('Alamat minimal 10 karakter.'), findsNothing);
      expect(find.textContaining('Alamat minimal'), findsNothing);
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
    testWidgets('judul, jawaban program dari pendaftaran, data akun dari profil, persetujuan diminta lagi', (tester) async {
      final saya = pendaftarContoh(nama: _kasusDewasa); // peserta dewasa "Siti Aminah", diterima, kelas A
      final p = await pasangForm(tester, saya: saya);
      expect(find.text('Perbarui pendaftaran'), findsOneWidget);
      expect(find.text('Simpan perubahan'), findsOneWidget);
      expect(find.text('Diterima'), findsOneWidget);
      expect(find.textContaining('tidak wajib diganti'), findsNothing);
      // Data akun selalu dari profil, bukan dari pendaftaran lama.
      expect(find.descendant(of: find.byKey(const ValueKey('ringkasan-akun')), matching: find.text('Rani Contoh')), findsOneWidget);
      expect(find.text('Siti Aminah'), findsNothing);
      expect(_isiKolom(tester, 'isian-motivasi'), startsWith('Saya ingin belajar bersama'));
      expect(_isiKolom(tester, 'isian-tambahan-asal'), 'Dari teman');

      // Tanpa centang ulang: ditolak di klien.
      await kirim(tester);
      expect(find.text('Semua persetujuan wajib dicentang.'), findsWidgets);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram), isEmpty);

      await centang(tester, 'setuju-data');
      await centang(tester, 'setuju-rekaman');
      await centang(tester, 'setuju-kontrak');
      await kirim(tester);
      final panggilan = p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram).single;
      expect((panggilan.data['data'] as Map)['nama'], 'Rani Contoh');
      expect((panggilan.data['data'] as Map)['kota'], 'Kota Contoh');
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

    testWidgets('mengubah staf: jawaban kuliah diisi dari pendaftaran', (tester) async {
      final saya = pendaftarContoh(nama: 'tentor menunggu');
      final p = await pasangForm(tester, peran: 'tentor', saya: saya);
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
      final p = await pasangForm(tester, saya: ditolak);
      expect(find.text('Tidak diterima'), findsOneWidget);
      expect(find.text('Catatan panitia: Berkas belum lengkap.'), findsOneWidget);
      expect(find.byKey(const ValueKey('tombol-kirim')), findsNothing);
      expect(find.byKey(const ValueKey('ringkasan-akun')), findsNothing);
      // Halangan: foto formal tidak dimuat.
      expect(p.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto), isEmpty);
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

    testWidgets('jawaban program dipulihkan dan bisa dihapus; kunci data akun dari draf lama diabaikan', (tester) async {
      final draf = PenyimpanDrafMemori({
        kunci: jsonEncode({
          'v': 1,
          'teks': {'nama': 'Nama Dari Draf', 'noHp': '089999999999', 'motivasi': 'Draf surat motivasi'},
          'minat': [
            {'kampus': 'UNAIR', 'jurusan': 'Kedokteran'},
          ],
          'tambahan': {'asal': 'Instagram'},
          'pilih': {'kelasSekolah': 'Kelas XI', 'tanggalLahir': '2011-01-01', 'eligible': 'ya'},
        }),
      });
      await pasangForm(tester, draf: draf);
      expect(_isiKolom(tester, 'isian-motivasi'), 'Draf surat motivasi');
      expect(_isiKolom(tester, 'isian-tambahan-asal'), 'Instagram');
      // Data akun tetap dari profil.
      final kartu = find.byKey(const ValueKey('ringkasan-akun'));
      expect(find.descendant(of: kartu, matching: find.text('Rani Contoh')), findsOneWidget);
      expect(find.text('Nama Dari Draf'), findsNothing);
      expect(find.textContaining('UNAIR'), findsNothing);
      expect(_barisAkun('nomorSnbp'), findsNothing);
      expect(_barisAkun('namaWali'), findsNothing);
      expect(find.byKey(const ValueKey('banner-draf')), findsOneWidget);
      await ketuk(tester, find.text('Hapus draf'));
      expect(find.byKey(const ValueKey('banner-draf')), findsNothing);
      expect(draf.isi.containsKey(kunci), isFalse);
    });

    testWidgets('mengetik menyimpan draf jawaban program saja; berhasil kirim menghapusnya', (tester) async {
      final draf = PenyimpanDrafMemori();
      await pasangForm(tester, draf: draf);
      expect(draf.isi, isEmpty);
      await isi(tester, 'isian-motivasi', 'Draf yang sedang kuketik');
      final tersimpan = jsonDecode(draf.isi[kunci]!) as Map;
      expect((tersimpan['teks'] as Map)['motivasi'], 'Draf yang sedang kuketik');
      expect((tersimpan['teks'] as Map).containsKey('nama'), isFalse);
      expect(tersimpan.containsKey('minat'), isFalse);
      expect((tersimpan['pilih'] as Map).keys.toList(), ['pilihanMapel']);
      final mentah = draf.isi[kunci]!;
      expect(mentah.contains('base64'), isFalse);
      expect(mentah.contains('setuju'), isFalse);
      expect(mentah.contains('foto'), isFalse);
      expect(mentah.contains('Rani'), isFalse);

      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(find.text('Pendaftaranmu terkirim'), findsOneWidget);
      expect(draf.isi.containsKey(kunci), isFalse);
    });

    testWidgets('draf rusak diabaikan tanpa galat', (tester) async {
      await pasangForm(tester, draf: PenyimpanDrafMemori({kunci: '{bukan json'}));
      expect(find.descendant(of: find.byKey(const ValueKey('ringkasan-akun')), matching: find.text('Rani Contoh')), findsOneWidget);
      expect(find.byKey(const ValueKey('banner-draf')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('draf peran lain tidak dipakai', (tester) async {
      final draf = PenyimpanDrafMemori({
        kunciDrafForm(uid: uidPesertaContoh, programId: _pid, peran: 'tentor'): jsonEncode({
          'v': 1,
          'teks': {'motivasi': 'Surat orang lain'},
        }),
      });
      await pasangForm(tester, draf: draf);
      expect(_isiKolom(tester, 'isian-motivasi'), isEmpty);
      expect(find.byKey(const ValueKey('banner-draf')), findsNothing);
    });
  });

  group('ukuran layar dan skala teks', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        final nama = '${lebar.toInt()}x${tinggi.toInt()} skala $skala';
        testWidgets('peserta di bawah 18 dengan profil belum lengkap: $nama', (tester) async {
          await pasangForm(tester, tanggalLahir: '2010-05-17', lebar: lebar, tinggi: tinggi, skala: skala, profilLengkap: false, fotoAkun: fotoAkunKosong);
          await kirim(tester);
          expect(find.byKey(const ValueKey('ringkasan-galat')), findsOneWidget);
          // Telusuri seluruh formulir bertahap: tiap bagian dan pesan galatnya sampai tombol kirim di paling bawah.
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Bimbel UTBK Angkatan Contoh',
            'Data dari akun',
            'Ubah di profil',
            'Nomor HP/WhatsApp belum diisi di profil.',
            'Asal sekolah belum diisi di profil.',
            'Nama orang tua atau wali belum diisi di profil.',
            'Foto formal belum ada di profil.',
            'Lengkapi di profil',
            'Surat motivasi',
            'Persetujuan',
            'Kirim pendaftaran',
          ]));
        });
        testWidgets('tentor dengan galat: $nama', (tester) async {
          await pasangForm(tester, peran: 'tentor', lebar: lebar, tinggi: tinggi, skala: skala);
          await kirim(tester);
          expect(find.byKey(const ValueKey('ringkasan-galat')), findsOneWidget);
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Bimbel UTBK Angkatan Contoh',
            'Data dari akun',
            'Foto formal',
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
          await pasangForm(tester, saya: pendaftarContoh(nama: _kasusDewasa), lebar: lebar, tinggi: tinggi, skala: skala, fotoAkun: fotoAkunBisaAdopsi);
          final a = await telusuriSemua(tester);
          expect(a.teks, containsAll([
            'Bimbel UTBK Angkatan Contoh',
            'Diterima',
            'Kamu diterima di Kelas A.',
            'Data dari akun',
            'Ubah di profil',
            'Foto formal dari pendaftaran sebelumnya akan dipakai dan disimpan di profil.',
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
          expect(c.teks, containsAll([
            'Seminar Contoh',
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
