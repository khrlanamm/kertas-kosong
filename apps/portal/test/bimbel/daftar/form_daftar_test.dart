import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart' show AsyncData;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_kabar.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/bimbel/providers_kabar.dart' show keadaanKabarProvider;
import 'package:portal/data/bimbel/teks_persetujuan.dart';
import 'package:portal/data/model.dart' show Pengguna;
import 'package:portal/halaman/bimbel/daftar/form/bagian_pertanyaan.dart';
import 'package:portal/halaman/bimbel/daftar/form/isian_form.dart';
import 'package:portal/halaman/bimbel/daftar/form/kolom.dart' show KotakSetuju;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/bimbel/pilih_foto.dart';
import 'package:portal/layanan/bimbel/tulis_materi.dart' show BerkasPilihan;
import 'package:portal/util/bimbel/draf_form.dart';
import 'package:portal/util/bimbel/gambar.dart' show FotoSiap;
import 'package:portal/util/bimbel/kabar.dart' show ButirKabar, KeadaanKabar, namaGambarJawaban, pesanBerkasTidakTerbaca, pesanBukanPdf, sisiMaksGambarJawaban;
import 'package:portal/widget/bimbel/bersama/provider_bersama.dart' show pembukaTautanProvider;
import 'package:portal/widget/pertanyaan.dart';
import 'package:portal/widget/spanduk.dart';
import 'package:portal/widget/umum.dart' show Label;

import '../bantu/bantu_telusur.dart';
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_daftar.dart';

// Formulir pendaftaran program: data akun dibaca dari profil (tidak diisi dan tidak dikirim), syarat jenjang, izin orang
// tua, isian staf, pertanyaan panitia (teks, pilihan, gambar, PDF), draf, dan bentuk masukan `daftarProgram`.

const String _pid = idProgramContoh;
const String _kasusDewasa = 'peserta dewasa gap year, diterima berkelas';
const String _s1 = Kontrak.jenjangS1;

/// Pasang formulir [peran] program contoh. Bawaan profil: [penggunaLengkap] dengan jenjang yang diterima peran itu.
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
  List<Override> tambahan = const [],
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
    pengguna: pengguna ?? penggunaLengkap(jenjang: peran == 'peserta' ? Kontrak.jenjangSma : _s1),
    aliranPengguna: aliranPengguna,
    sekarang: sekarang,
    draf: draf,
    tambahan: tambahan,
    lebar: lebar,
    tinggi: tinggi,
    skala: skala,
  );
}

Future<void> centang(WidgetTester tester, String kunci) => ketuk(tester, find.descendant(of: find.byKey(ValueKey(kunci)), matching: find.byType(Checkbox)));

/// Tekan tombol kirim, lalu tutup pesan bawahnya: selama tampil ia menutupi tombol itu.
Future<void> kirim(WidgetTester tester) async {
  await ketuk(tester, find.byKey(const ValueKey('tombol-kirim')));
  await tutupPesan(tester);
}

Map<String, Object?> _payload(Pasangan p) => p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram).single.data;

List<PanggilanFungsi> _terkirim(Pasangan p) => p.fungsi.panggilanUntuk(Kontrak.callableDaftarProgram);

/// Baris data profil di kartu "Data dari profil".
Finder _barisAkun(String kunci) => find.byKey(ValueKey('akun-$kunci'));

Finder _diBaris(String kunci, String teks) => find.descendant(of: _barisAkun(kunci), matching: find.text(teks));

Finder _tanya(String qid) => find.byKey(ValueKey('pertanyaan-$qid'));

Finder _diTanya(String qid, Finder f) => find.descendant(of: _tanya(qid), matching: f);

Finder _kolomJawaban(String qid) => _diTanya(qid, find.byType(TextField));

Future<void> _jawab(WidgetTester tester, String qid, String teks) async {
  await tester.ensureVisible(_kolomJawaban(qid));
  await tester.enterText(_kolomJawaban(qid), teks);
  await tester.pump();
}

String _isiJawaban(WidgetTester tester, String qid) => tester.widget<TextField>(_kolomJawaban(qid)).controller!.text;

Finder _diRingkasan(String teks) => find.descendant(of: find.byKey(const ValueKey('ringkasan-galat')), matching: find.text(teks));

/// Seluruh [f] terlihat: di dalam layar formulir, di bawah bilah atas dan di atas pesan bawah bila ada.
void _harusTerlihat(WidgetTester tester, Finder f) {
  final layar = tester.getRect(find.byType(Scrollable).first);
  final pesan = find.byType(SnackBar);
  final bawah = pesan.evaluate().isEmpty ? layar.bottom : tester.getRect(find.descendant(of: pesan, matching: find.byType(Material)).first).top;
  final kotak = tester.getRect(f);
  expect(kotak.top >= layar.top && kotak.bottom <= bawah, isTrue, reason: '$f berada di $kotak, yang terlihat ${layar.top} sampai $bawah');
}

Future<void> _lengkapiPeserta(WidgetTester tester) async {
  await centang(tester, 'setuju-data');
  await centang(tester, 'setuju-rekaman');
  await centang(tester, 'setuju-kontrak');
}

Future<void> _lengkapiStaf(WidgetTester tester, {List<String> mapel = const ['pk', 'pm']}) async {
  for (final m in mapel) {
    await ketuk(tester, find.descendant(of: find.byKey(ValueKey('mapel-$m')), matching: find.byType(Checkbox)));
  }
  await isi(tester, 'isian-pengalaman', 'Pernah mengajar privat dua tahun.');
  await centang(tester, 'setuju-data');
  await centang(tester, 'setuju-rekaman');
  await centang(tester, 'setuju-tampil-tim');
  await centang(tester, 'setuju-kesanggupan');
}

const Map<String, Object?> _setujuDewasa = {'data': true, 'versi': Kontrak.versiKebijakan, 'rekaman': true, 'kontrak': true};

/// Program contoh tanpa mapel [id], seperti sesudah panitia menghapusnya di langkah Struktur.
ProgramBimbel _programTanpaMapel(String id) {
  final mapel = kasusSah('program').firstWhere((k) => k.nama.startsWith('bimbel lengkap')).data['mapel'] as List;
  return programDaftar(timpa: {'mapel': [for (final m in mapel) if ((m as Map)['id'] != id) m]});
}

/// Program contoh yang pertanyaan pesertanya [pertanyaan].
ProgramBimbel _programTanya(List<Map<String, Object?>> pertanyaan) => programDaftar(
  timpa: {
    'pendaftaran': {
      'peserta': {'info': '', 'pertanyaan': pertanyaan, 'jenjang': ['sma', 'gapYear']},
    },
  },
);

Map<String, Object?> _q(String id, String jenis, {String? label, bool wajib = false, Map<String, Object?> lain = const {}}) =>
    {'id': id, 'label': label ?? 'Pertanyaan $id', 'jenis': jenis, 'wajib': wajib, ...lain};

List<Map<String, Object?>> _opsi(int n) => [for (var i = 1; i <= n; i++) {'id': 'o$i', 'label': 'Opsi $i'}];

/// PDF palsu sepanjang [byte] (tanda tangan `%PDF-`).
Uint8List _pdf([int byte = 64]) => Uint8List(byte)..setRange(0, 5, ascii.encode('%PDF-'));

Override _pdfPalsu(Uint8List data, {String nama = 'bukti.pdf'}) =>
    pemilihPdfDaftarProvider.overrideWithValue(() async => BerkasPilihan(nama: nama, ukuran: data.length, data: data));

/// Pemerkecil gambar jawaban palsu yang mencatat sisi maksimum yang diminta.
Override _perkecilJawaban(Uint8List hasil, [List<int>? sisi]) => siapkanFotoBersisiProvider.overrideWithValue((bytes, {required sisiMaks}) async {
  sisi?.add(sisiMaks);
  return (bytes: hasil, lebar: 720, tinggi: sisiMaks, tipe: 'image/jpeg');
});

/// Pendaftaran milik akun uji yang sudah punya berkas tersimpan di pertanyaan `bukti`.
PendaftarProgram _sayaBerberkas({String nama = 'lama.pdf', String tipe = 'application/pdf'}) {
  final k = kasusSah('pendaftar').firstWhere((k) => k.nama == _kasusDewasa);
  final data = Map<String, dynamic>.from(k.data);
  data['data'] = Map<String, dynamic>.from(data['data'] as Map)
    ..['isian'] = {
      'bukti': {
        'berkas': {'path': 'foto/$_pid/$uidPesertaContoh/tanya_bukti_0123', 'nama': nama, 'tipe': tipe, 'ukuran': 1234},
      },
    };
  return PendaftarProgram.dariMap(uidPesertaContoh, data, programIdInduk: _pid);
}

void main() {
  setUpAll(siapkanLokal);

  group('peserta dewasa', () {
    testWidgets('data profil hanya dibaca; yang dikirim hanya persetujuan dan jawaban, dengan batas 120 detik', (tester) async {
      final p = await pasangForm(tester);
      expect(find.text('Daftar sebagai Peserta'), findsOneWidget);
      expect(find.text('Untuk: Siswa SMA, Gap Year.'), findsOneWidget);
      final kartu = find.byKey(const ValueKey('ringkasan-akun'));
      expect(find.descendant(of: kartu, matching: find.byType(TextField)), findsNothing);
      expect(_diBaris('nama', 'Rani Contoh'), findsOneWidget);
      expect(_diBaris('noHp', '081234567890'), findsOneWidget);
      expect(_diBaris('tanggalLahir', '20 Januari 2005'), findsOneWidget);
      expect(_diBaris('alamat', 'Jalan Contoh Nomor 1, Kota Contoh, Jawa Timur 61155'), findsOneWidget);
      expect(_diBaris('jenjang', 'Siswa SMA'), findsOneWidget);
      expect(_diBaris('sekolah', 'SMA Contoh 1'), findsOneWidget);
      expect(_diBaris('kelas', 'XII'), findsOneWidget);
      expect(_diBaris('minat', 'Teknik Contoh, Universitas Contoh'), findsOneWidget);
      // Email dari akun masuk (Firebase Auth), bukan isian.
      expect(find.descendant(of: kartu, matching: find.text('palsu@contoh.id')), findsOneWidget);
      // Foto Profil: pratinjau kecil, tanpa pemilih foto di formulir.
      expect(find.byKey(const ValueKey('pratinjau-foto-akun')), findsOneWidget);
      expect(find.text('Lengkapi di profil'), findsNothing);
      expect(find.byKey(const ValueKey('setuju-izin-orang-tua')), findsNothing);
      expect(find.byKey(const ValueKey('isian-pengalaman')), findsNothing);

      await _jawab(tester, 'asal', 'Dari teman');
      await _lengkapiPeserta(tester);
      await kirim(tester);

      expect(_payload(p), {
        'programId': _pid,
        'peran': 'peserta',
        'data': {'setuju': _setujuDewasa},
        'isian': {
          'asal': {'teks': 'Dari teman'},
        },
      });
      expect(_terkirim(p).single.batas, const Duration(seconds: 120));
      expect(p.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoAkun), hasLength(1));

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

    testWidgets('layar sukses membuka pesan penerimaan begitu diterima, tidak selama menunggu (A-194)', (tester) async {
      final tombol = find.byKey(const ValueKey('pesan-penerimaan-$_pid'));
      final pesan = Kabar(
        id: 'penerimaan-peserta',
        programId: _pid,
        judul: 'Selamat, kamu diterima',
        isi: 'Gabung grup WhatsApp peserta.',
        jenis: JenisKabar.formulir,
        popup: true,
        mulai: DateTime.utc(2027),
        status: StatusKabar.terbit,
        formulir: const FormulirKabar(labelKonfirmasi: 'Sudah bergabung grup'),
        sumber: Kontrak.sumberKabarPenerimaan,
      );
      for (final status in ['diterima', 'menunggu']) {
        await pasangForm(
          tester,
          fungsi: FakeFungsiBimbel()..atur(Kontrak.callableDaftarProgram, {'status': status}),
          program: programDaftar(timpa: {'seleksi': 'otomatis'}),
          tambahan: [
            keadaanKabarProvider.overrideWithValue(AsyncData(KeadaanKabar(butir: [ButirKabar(kabar: pesan)], sekarang: waktuBuka))),
          ],
        );
        await _lengkapiPeserta(tester);
        await kirim(tester);
        expect(find.text('Pendaftaranmu terkirim'), findsOneWidget);
        expect(tombol, status == 'diterima' ? findsOneWidget : findsNothing, reason: status);
        if (status != 'diterima') continue;
        // Di tengah kartu, di atas tombol lanjut.
        final lanjut = tester.getRect(find.byKey(const ValueKey('tombol-lanjut')));
        expect(tester.getRect(tombol).center.dx, closeTo(lanjut.center.dx, 1));
        expect(tester.getRect(tombol).bottom, lessThan(lanjut.top));
        await ketuk(tester, tombol);
        expect(find.text('Selamat, kamu diterima'), findsOneWidget);
        expect(find.text('Sudah bergabung grup'), findsOneWidget);
      }
    });

    testWidgets('persetujuan wajib: satu centang kurang menahan pengiriman', (tester) async {
      final p = await pasangForm(tester);
      await centang(tester, 'setuju-data');
      await centang(tester, 'setuju-rekaman');
      await kirim(tester);
      expect(_diRingkasan(pesanSemuaPersetujuan), findsOneWidget);
      expect(_terkirim(p), isEmpty);
      await centang(tester, 'setuju-kontrak');
      await kirim(tester);
      expect(_terkirim(p), hasLength(1));
    });

    testWidgets('teks persetujuan menyebut siapa melihat apa, nama tampil, kebijakan privasi, dan versinya', (tester) async {
      await pasangForm(tester);
      expect(find.textContaining('semua akun yang masuk ke portal ini'), findsWidgets);
      expect(find.textContaining('Foto dan berkas hanya bisa dibuka olehku dan panitia'), findsOneWidget);
      expect(find.byKey(const ValueKey('tautan-privasi')), findsOneWidget);
      expect(find.textContaining('kertaskosong.id/privasi'), findsOneWidget);
      expect(find.textContaining('versi ${Kontrak.versiKebijakan}'), findsWidgets);
      expect(find.textContaining('"Rani C."'), findsOneWidget);
    });

    testWidgets('nama tampil mengikuti program.tampilNama (lengkap)', (tester) async {
      await pasangForm(tester, program: programDaftar(timpa: {'tampilNama': 'lengkap'}));
      expect(find.textContaining('"Rani Contoh" (nama lengkapku)'), findsOneWidget);
    });
  });

  group('data dari profil', () {
    testWidgets('profil belum lengkap: spanduk, tombol ke Profil, dan pengiriman ditahan', (tester) async {
      final p = await pasangForm(tester, pengguna: penggunaLengkap(kota: ''));
      expect(find.byKey(const ValueKey('akun-belum-lengkap')), findsOneWidget);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(_diRingkasan(pesanProfilBelumLengkap), findsOneWidget);
      expect(_terkirim(p), isEmpty);
      await ketuk(tester, find.byKey(const ValueKey('tombol-lengkapi-profil')));
      expect(p.lokasi, '/profil');
      expect(find.text('Profil palsu ke=/program/$_pid/daftar/peserta'), findsOneWidget);
    });

    testWidgets('Data profil dan Data status terbuka di awal dan bisa ditutup; tombol dan peringatan tetap terlihat', (tester) async {
      await pasangForm(tester, pengguna: penggunaLengkap(kota: ''));
      final profil = find.byKey(const ValueKey('akun-data-profil'));
      final status = find.byKey(const ValueKey('akun-data-status'));
      Finder di(Finder kotak, String kunci) => find.descendant(of: kotak, matching: _barisAkun(kunci));
      for (final k in ['nama', 'noHp', 'tanggalLahir', 'alamat']) {
        expect(di(profil, k), findsOneWidget, reason: k);
        expect(di(status, k), findsNothing, reason: k);
      }
      for (final k in ['jenjang', 'sekolah', 'kelas', 'minat']) {
        expect(di(status, k), findsOneWidget, reason: k);
        expect(di(profil, k), findsNothing, reason: k);
      }
      expect(find.descendant(of: profil, matching: find.byKey(const ValueKey('pratinjau-foto-akun'))), findsOneWidget);

      await ketuk(tester, find.text('Data profil'));
      await ketuk(tester, find.text('Data status'));
      expect(_barisAkun('nama'), findsNothing);
      expect(_barisAkun('sekolah'), findsNothing);
      expect(find.byKey(const ValueKey('tombol-ubah-profil')), findsOneWidget);
      expect(find.byKey(const ValueKey('akun-belum-lengkap')), findsOneWidget);
      expect(find.byKey(const ValueKey('tombol-lengkapi-profil')), findsOneWidget);

      await ketuk(tester, find.text('Data status'));
      expect(_diBaris('sekolah', 'SMA Contoh 1'), findsOneWidget);
      expect(_barisAkun('nama'), findsNothing, reason: 'kotak lain tetap tertutup');
    });

    testWidgets('hanya foto yang belum ada: pesan foto profil, sama dengan server', (tester) async {
      final p = await pasangForm(tester, pengguna: penggunaLengkap(adaFoto: false), fotoAkun: fotoAkunKosong);
      expect(find.byKey(const ValueKey('galat-foto-akun')), findsOneWidget);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(_diRingkasan(pesanFotoProfilBelumAda), findsOneWidget);
      expect(_terkirim(p), isEmpty);
    });

    testWidgets('Ubah di profil membawa tujuan beserta query, lalu kembali dengan isian utuh', (tester) async {
      final p = await pasangForm(tester, ke: '/beranda');
      await _jawab(tester, 'asal', 'Jawaban yang belum selesai');
      await centang(tester, 'setuju-data');
      await ketuk(tester, find.byKey(const ValueKey('tombol-ubah-profil')));
      expect(p.lokasi, '/profil');
      expect(find.text('Profil palsu ke=${Uri(path: '/program/$_pid/daftar/peserta', queryParameters: {'ke': '/beranda'})}'), findsOneWidget);
      await ketuk(tester, find.text('Kembali palsu'));
      expect(p.lokasi, '/program/$_pid/daftar/peserta');
      expect(_isiJawaban(tester, 'asal'), 'Jawaban yang belum selesai');
      expect(tester.widget<KotakSetuju>(find.byKey(const ValueKey('setuju-data'))).nilai, isTrue);
    });

    testWidgets('kartu mengikuti profil terbaru tanpa membuka ulang formulir', (tester) async {
      final profil = StreamController<Pengguna?>();
      addTearDown(profil.close);
      profil.add(penggunaLengkap(kota: ''));
      final p = await pasangForm(tester, aliranPengguna: profil.stream);
      expect(find.byKey(const ValueKey('akun-belum-lengkap')), findsOneWidget);
      profil.add(penggunaLengkap(kota: 'Kota Baru'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('akun-belum-lengkap')), findsNothing);
      expect(find.descendant(of: _barisAkun('alamat'), matching: find.textContaining('Kota Baru')), findsOneWidget);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(_terkirim(p), hasLength(1));
    });

    testWidgets('tinggal di luar negeri: negara tampil, alamat disebut alamat di Indonesia, dan bisa mendaftar', (tester) async {
      final p = await pasangForm(tester, pengguna: penggunaLengkap(negara: 'Malaysia', kotaLuar: 'Kuala Lumpur', noHp: '+60123456789'));
      expect(_diBaris('negara', 'Kuala Lumpur, Malaysia'), findsOneWidget);
      expect(_diBaris('alamat', 'Alamat di Indonesia'), findsOneWidget);
      expect(_diBaris('noHp', '+60123456789'), findsOneWidget);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(_terkirim(p), hasLength(1));
    });

    testWidgets('foto gagal dimuat: tidak menahan, dan Coba lagi memuat ulang', (tester) async {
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
  });

  group('di bawah 18 tahun', () {
    testWidgets('izin orang tua wajib dan ikut terkirim', (tester) async {
      // Jam server 2027-02-01: lahir 2010-05-17 berusia 16.
      final p = await pasangForm(tester, pengguna: penggunaLengkap(tanggalLahir: '2010-05-17'));
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(_diRingkasan(pesanIzinOrangTua), findsOneWidget);
      expect(_terkirim(p), isEmpty);
      await centang(tester, 'setuju-izin-orang-tua');
      await kirim(tester);
      expect(_payload(p)['data'], {
        'setuju': {..._setujuDewasa, 'izinOrangTua': true},
      });
    });

    testWidgets('tepat 18 tahun hari ini (tanggal WIB): izin tidak diminta; sehari kurang diminta', (tester) async {
      await pasangForm(tester, pengguna: penggunaLengkap(tanggalLahir: '2009-02-01'));
      expect(find.byKey(const ValueKey('setuju-izin-orang-tua')), findsNothing);
      await pasangForm(tester, pengguna: penggunaLengkap(tanggalLahir: '2009-02-02'));
      expect(find.byKey(const ValueKey('setuju-izin-orang-tua')), findsOneWidget);
    });
  });

  testWidgets('program draf: formulirnya belum bisa dibuka, bukan "sudah ditutup" (A-199)', (tester) async {
    await pasangForm(tester, program: programDaftar(timpa: {'status': 'draf'}));
    expect(find.text('Program masih draf'), findsOneWidget);
    expect(find.textContaining('buat program uji'), findsOneWidget);
    expect(find.textContaining('sudah ditutup'), findsNothing);
    expect(find.byKey(const ValueKey('tombol-kirim')), findsNothing);
  });

  group('syarat jenjang', () {
    testWidgets('jenjang tidak diterima: alasan dan tombol ke Profil, tanpa formulir', (tester) async {
      final p = await pasangForm(tester, pengguna: penggunaLengkap(jenjang: _s1));
      expect(find.text('Pendaftaran ini bukan untuk statusmu'), findsOneWidget);
      expect(
        find.textContaining('Pendaftaran peserta hanya untuk Siswa SMA, Gap Year. Status di profilmu: Mahasiswa/Lulusan S1.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('tombol-kirim')), findsNothing);
      await ketuk(tester, find.byKey(const ValueKey('tombol-buka-profil')));
      expect(p.lokasi, '/profil');
      expect(find.text('Profil palsu ke=/program/$_pid/daftar/peserta'), findsOneWidget);
    });

    testWidgets('siswa SMA tidak bisa mendaftar tentor', (tester) async {
      await pasangForm(tester, peran: 'tentor', pengguna: penggunaLengkap());
      expect(find.textContaining('Pendaftaran tentor hanya untuk Mahasiswa/Lulusan S1, Mahasiswa/Lulusan S2.'), findsOneWidget);
      expect(find.byKey(const ValueKey('tombol-kirim')), findsNothing);
    });

    testWidgets('formulir muncul setelah status di profil diperbarui', (tester) async {
      final profil = StreamController<Pengguna?>();
      addTearDown(profil.close);
      profil.add(penggunaLengkap(jenjang: _s1));
      await pasangForm(tester, aliranPengguna: profil.stream);
      expect(find.byKey(const ValueKey('tombol-kirim')), findsNothing);
      profil.add(penggunaLengkap(jenjang: Kontrak.jenjangGapYear));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('tombol-kirim')), findsOneWidget);
      expect(_diBaris('tahunLulus', '2025'), findsOneWidget);
    });

    testWidgets('yang sudah mendaftar tetap bisa memperbarui walau statusnya tidak lagi diterima', (tester) async {
      await pasangForm(tester, saya: pendaftarContoh(nama: _kasusDewasa), pengguna: penggunaLengkap(jenjang: _s1));
      expect(find.text('Perbarui pendaftaran'), findsOneWidget);
      expect(find.byKey(const ValueKey('tombol-kirim')), findsOneWidget);
    });

    testWidgets('panitia belum memilih jenjang: belum dibuka bagi pendaftar baru saja', (tester) async {
      final tanpa = programDaftar(
        timpa: {
          'pendaftaran': {
            'peserta': {'info': '', 'pertanyaan': <Object?>[]},
          },
        },
      );
      await pasangForm(tester, program: tanpa);
      expect(find.text('Pendaftaran peserta belum dibuka'), findsOneWidget);
      expect(find.byKey(const ValueKey('tombol-kirim')), findsNothing);
      await pasangForm(tester, program: tanpa, saya: pendaftarContoh(nama: _kasusDewasa));
      expect(find.byKey(const ValueKey('tombol-kirim')), findsOneWidget);
    });
  });

  group('tentor dan fasilitator', () {
    testWidgets('kolom pengalaman dibacakan dengan namanya saja, tanpa petunjuk memilih mapel di atasnya', (tester) async {
      final semantik = tester.ensureSemantics();
      await pasangForm(tester, peran: 'tentor');
      final kolom = find.descendant(of: find.byKey(const ValueKey('isian-pengalaman')), matching: find.byType(TextField));
      await tester.ensureVisible(kolom);
      await tester.pumpAndSettle();
      expect(namaKolomTerbaca(tester, kolom), startsWith('Pengalaman mengajar (tidak wajib)'));
      semantik.dispose();
    });

    testWidgets('tentor: persetujuan, mapel, pengalaman, dan kesanggupan; data kuliah dari profil', (tester) async {
      final p = await pasangForm(tester, peran: 'tentor');
      expect(find.text('Daftar sebagai Tentor'), findsOneWidget);
      expect(_diBaris('s1', 'Matematika, Fakultas Contoh, Universitas Contoh (masuk 2023)'), findsOneWidget);
      expect(_barisAkun('sekolah'), findsNothing);
      expect(find.byKey(const ValueKey('setuju-kontrak')), findsNothing);
      expect(find.text('Penalaran Umum'), findsOneWidget);
      await _lengkapiStaf(tester);
      await kirim(tester);
      expect(_payload(p), {
        'programId': _pid,
        'peran': 'tentor',
        'data': {
          'setuju': {'data': true, 'versi': Kontrak.versiKebijakan, 'rekaman': true, 'tampilTim': true},
          'pilihanMapel': ['pk', 'pm'],
          'pengalaman': 'Pernah mengajar privat dua tahun.',
          'kesanggupan': true,
        },
      });
      expect(find.text('Pendaftaranmu terkirim'), findsOneWidget);
    });

    testWidgets('S2: kuliah S2 dan S1 tampil, dan tampil di tim boleh tidak dicentang', (tester) async {
      final p = await pasangForm(tester, peran: 'fasilitator', pengguna: penggunaLengkap(jenjang: Kontrak.jenjangS2));
      expect(_diBaris('jenjang', 'Mahasiswa/Lulusan S2'), findsOneWidget);
      expect(_barisAkun('s2'), findsOneWidget);
      expect(_barisAkun('s1'), findsOneWidget);
      await ketuk(tester, find.descendant(of: find.byKey(const ValueKey('mapel-pu')), matching: find.byType(Checkbox)));
      await centang(tester, 'setuju-data');
      await centang(tester, 'setuju-rekaman');
      await centang(tester, 'setuju-kesanggupan');
      await kirim(tester);
      final data = _payload(p)['data'] as Map;
      expect(data['pilihanMapel'], ['pu']);
      expect(data['pengalaman'], '');
      expect((data['setuju'] as Map)['tampilTim'], isFalse);
    });

    testWidgets('mapel maksimal tiga, minimal satu, dan kesanggupan wajib', (tester) async {
      final p = await pasangForm(tester, peran: 'tentor');
      await _lengkapiStaf(tester, mapel: const ['pu', 'ppu', 'pbm']);
      expect(tester.widget<CheckboxListTile>(find.byKey(const ValueKey('mapel-pk'))).onChanged, isNull);
      expect(find.textContaining('Sudah 3 mapel'), findsOneWidget);
      for (final m in ['pu', 'ppu', 'pbm']) {
        await ketuk(tester, find.descendant(of: find.byKey(ValueKey('mapel-$m')), matching: find.byType(Checkbox)));
      }
      await centang(tester, 'setuju-kesanggupan');
      await kirim(tester);
      expect(_diRingkasan('Pilih 1 sampai 3 mapel.'), findsOneWidget);
      expect(_diRingkasan(pesanKesanggupan), findsOneWidget);
      expect(_terkirim(p), isEmpty);
    });

    testWidgets('urutan centang menjadi Pilihan 1, 2, 3 dan dikirim menurut urutan itu', (tester) async {
      Finder nomor(String m) => find.byKey(ValueKey('nomor-mapel-$m'));
      String teksNomor(String m) => tester.widget<Label>(nomor(m)).teks;
      Future<void> ketukMapel(String m) => ketuk(tester, find.descendant(of: find.byKey(ValueKey('mapel-$m')), matching: find.byType(Checkbox)));

      final p = await pasangForm(tester, peran: 'fasilitator');
      expect(find.text('Pilih 1 sampai 3 mapel yang ingin kamu pegang sebagai fasilitator.'), findsOneWidget);
      expect(find.byKey(const ValueKey('info-urutan-mapel')), findsOneWidget);
      expect(find.text('Urutan pilihan menentukan prioritas'), findsOneWidget);
      expect(find.textContaining('Pilihan 1 adalah pilihan utamamu'), findsOneWidget);
      expect(nomor('pm'), findsNothing);

      await ketukMapel('pm');
      await ketukMapel('pu');
      await ketukMapel('pk');
      expect(teksNomor('pm'), 'Pilihan 1');
      expect(teksNomor('pu'), 'Pilihan 2');
      expect(teksNomor('pk'), 'Pilihan 3');

      // Lepas Pilihan 1: yang lain naik; dicentang lagi menjadi pilihan terakhir.
      await ketukMapel('pm');
      expect(nomor('pm'), findsNothing);
      expect(teksNomor('pu'), 'Pilihan 1');
      expect(teksNomor('pk'), 'Pilihan 2');
      await ketukMapel('pm');
      expect(teksNomor('pm'), 'Pilihan 3');

      await centang(tester, 'setuju-data');
      await centang(tester, 'setuju-rekaman');
      await centang(tester, 'setuju-kesanggupan');
      await kirim(tester);
      expect((_payload(p)['data'] as Map)['pilihanMapel'], ['pu', 'pk', 'pm']);
    });

    testWidgets('teks persetujuan staf: rekaman dapat dilihat semua akun, tampil di tim tidak wajib', (tester) async {
      await pasangForm(tester, peran: 'tentor');
      expect(find.textContaining('Wajah dan suaraku bisa terlihat dan terdengar di rekaman'), findsOneWidget);
      expect(find.textContaining('semua akun yang masuk ke portal ini'), findsWidgets);
      expect(find.text('Tidak wajib.'), findsOneWidget);
    });
  });

  group('pertanyaan dari panitia: teks dan pilihan', () {
    testWidgets('teks wajib, dengan batas karakter dari pertanyaan', (tester) async {
      final p = await pasangForm(tester, program: _programTanya([_q('asal', 'teks', label: 'Asal', wajib: true, lain: {'maks': 20})]));
      expect(find.text('Asal\u00A0*'), findsOneWidget);
      expect(tester.widget<TextField>(_kolomJawaban('asal')).maxLength, 20);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(_diRingkasan('Pertanyaan "Asal" wajib diisi.'), findsOneWidget);
      expect(_terkirim(p), isEmpty);
      await _jawab(tester, 'asal', 'Dari teman');
      await kirim(tester);
      expect(_payload(p)['isian'], {
        'asal': {'teks': 'Dari teman'},
      });
    });

    testWidgets('kurang dari 5 opsi memakai tombol radio, 5 opsi atau lebih memakai daftar tarik', (tester) async {
      final p = await pasangForm(
        tester,
        program: _programTanya([
          _q('empat', 'pilihan', wajib: true, lain: {'opsi': _opsi(4)}),
          _q('lima', 'pilihan', wajib: true, lain: {'opsi': _opsi(5)}),
        ]),
      );
      expect(_diTanya('empat', find.byType(RadioListTile<String>)), findsNWidgets(4));
      expect(_diTanya('empat', find.byType(DropdownButtonFormField<String>)), findsNothing);
      expect(_diTanya('lima', find.byType(DropdownButtonFormField<String>)), findsOneWidget);
      expect(_diTanya('lima', find.byType(RadioListTile<String>)), findsNothing);

      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(_diRingkasan('Pertanyaan "Pertanyaan empat" wajib diisi.'), findsOneWidget);
      expect(_diRingkasan('Pertanyaan "Pertanyaan lima" wajib diisi.'), findsOneWidget);

      await ketuk(tester, _diTanya('empat', find.text('Opsi 2')));
      await ketuk(tester, _diTanya('lima', find.byType(DropdownButtonFormField<String>)));
      await tester.tap(find.text('Opsi 5').last);
      await tester.pumpAndSettle();
      await kirim(tester);
      expect(_payload(p)['isian'], {
        'empat': {
          'pilihan': ['o2'],
        },
        'lima': {
          'pilihan': ['o5'],
        },
      });
    });

    testWidgets('pilihan yang tidak wajib bisa dikosongkan lagi', (tester) async {
      final p = await pasangForm(tester, program: _programTanya([_q('p', 'pilihan', lain: {'opsi': _opsi(2)})]));
      await ketuk(tester, find.text('Opsi 1'));
      await ketuk(tester, find.text('Kosongkan pilihan'));
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(_payload(p).containsKey('isian'), isFalse);
    });

    testWidgets('keterangan banyak baris dengan alamat web yang bisa diketuk, dan gambar penjelas', (tester) async {
      final dibuka = <String>[];
      await pasangForm(
        tester,
        program: _programTanya([
          _q('asal', 'teks', lain: {
            'keterangan': 'Baca dulu.\nPanduan: https://contoh.id/panduan.',
            'ilustrasi': 'https://firebasestorage.googleapis.com/v0/b/kertaskosongid.firebasestorage.app/o/pertanyaan%2Fx.png?alt=media&token=a',
          }),
        ]),
        tambahan: [
          pembukaTautanProvider.overrideWithValue((url) async {
            dibuka.add(url);
            return true;
          }),
        ],
      );
      expect(_diTanya('asal', find.byType(TeksBertautan)), findsOneWidget);
      expect(_diTanya('asal', find.byType(GambarPertanyaan)), findsOneWidget);
      final tautan = find.textRange.ofSubstring('https://contoh.id/panduan');
      await tester.ensureVisible(find.byType(TeksBertautan));
      await tester.pumpAndSettle();
      await tester.tapOnText(tautan);
      await tester.pumpAndSettle();
      expect(dibuka, ['https://contoh.id/panduan']);
      expect(tester.takeException(), isNull);
    });
  });

  group('pertanyaan dari panitia: unggahan', () {
    final tanyaGambar = _programTanya([_q('layar', 'gambar', label: 'Tangkapan layar')]);
    final tanyaPdf = _programTanya([_q('bukti', 'berkas', label: 'Bukti', wajib: true)]);

    testWidgets('gambar diperkecil di ponsel lalu dikirim', (tester) async {
      final sisi = <int>[];
      final p = await pasangForm(
        tester,
        program: tanyaGambar,
        tambahan: [pilihFotoPalsu(pngKecil, nama: 'layar.png'), _perkecilJawaban(jpegKecil, sisi)],
      );
      await ketuk(tester, find.text('Pilih gambar'));
      expect(sisi, [sisiMaksGambarJawaban]);
      // Isinya sekarang JPEG, jadi ekstensinya ikut diganti.
      expect(find.textContaining('Akan diunggah: layar.jpg'), findsOneWidget);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(_payload(p)['berkas'], {
        'layar': {'tipe': 'image/jpeg', 'base64': base64Encode(jpegKecil), 'nama': 'layar.jpg'},
      });
    });

    test('nama berkas gambar mengikuti jenis isinya', () {
      expect(namaGambarJawaban('layar.PNG', 'image/jpeg'), 'layar.jpg');
      expect(namaGambarJawaban('IMG_1.heic', 'image/jpeg'), 'IMG_1.jpg');
      expect(namaGambarJawaban('pindai.jpeg', 'image/jpeg'), 'pindai.jpeg');
      expect(namaGambarJawaban('pindai.JPG', 'image/jpeg'), 'pindai.JPG');
      expect(namaGambarJawaban('nilai 3.12', 'image/jpeg'), 'nilai 3.12.jpg');
      expect(namaGambarJawaban('', 'image/jpeg'), 'berkas.jpg');
      expect(namaGambarJawaban('gambar.webp', 'image/webp'), 'gambar.webp');
      final panjang = namaGambarJawaban('${'a' * 300}.png', 'image/jpeg');
      expect(panjang.length, Kontrak.batasJawabanBerkasNamaMaks);
      expect(panjang, endsWith('a.jpg'));
    });

    testWidgets('selagi gambar diperkecil pengiriman ditahan, lalu gambarnya ikut terkirim', (tester) async {
      final selesai = Completer<FotoSiap>();
      final p = await pasangForm(
        tester,
        program: tanyaGambar,
        tambahan: [pilihFotoPalsu(pngKecil, nama: 'layar.png'), siapkanFotoBersisiProvider.overrideWithValue((bytes, {required sisiMaks}) => selesai.future)],
      );
      await _lengkapiPeserta(tester);
      // Tanpa pumpAndSettle selama pemrosesan: penanda berputarnya tidak pernah diam.
      await tester.ensureVisible(find.text('Pilih gambar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilih gambar'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Memproses'), findsOneWidget);
      final tombol = find.byKey(const ValueKey('tombol-kirim'));
      await tester.ensureVisible(tombol);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(tombol);
      await tester.pump(const Duration(milliseconds: 400));
      expect(_terkirim(p), isEmpty);
      expect(find.text(pesanGambarMasihDiproses), findsOneWidget);

      selesai.complete((bytes: jpegKecil, lebar: 720, tinggi: 960, tipe: 'image/jpeg'));
      await tester.pumpAndSettle();
      // Selama tampil, pesan tadi menutupi tombol kirim.
      await tutupPesan(tester);
      await kirim(tester);
      expect((_payload(p)['berkas'] as Map).keys, ['layar']);
    });

    testWidgets('gambar yang tetap di atas 2 MB ditolak dan menahan pengiriman sampai dibatalkan', (tester) async {
      final besar = Uint8List(Kontrak.batasJawabanBerkasMaksByte + 1);
      final p = await pasangForm(tester, program: tanyaGambar, tambahan: [pilihFotoPalsu(pngKecil), _perkecilJawaban(besar)]);
      await ketuk(tester, find.text('Pilih gambar'));
      expect(find.text(pesanGalatGambarDaftar), findsOneWidget);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(_terkirim(p), isEmpty);
      await ketuk(tester, find.text('Batal pilih'));
      expect(find.text(pesanGalatGambarDaftar), findsNothing);
      await kirim(tester);
      expect(_payload(p).containsKey('berkas'), isFalse);
    });

    testWidgets('PDF wajib: kosong ditahan, lalu berkas yang dipilih dikirim', (tester) async {
      final data = _pdf();
      final p = await pasangForm(tester, program: tanyaPdf, tambahan: [_pdfPalsu(data)]);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(_diRingkasan('Pertanyaan "Bukti" wajib diisi.'), findsOneWidget);
      await ketuk(tester, find.text('Pilih berkas'));
      expect(find.textContaining('Akan diunggah: bukti.pdf'), findsOneWidget);
      await kirim(tester);
      expect(_payload(p)['berkas'], {
        'bukti': {'tipe': 'application/pdf', 'base64': base64Encode(data), 'nama': 'bukti.pdf'},
      });
    });

    for (final (nama, data, sebab) in [
      ('sedikit di atas 2 MB', _pdf(Kontrak.batasJawabanBerkasMaksByte + 1), 'sedikit di atas 2 MB'),
      ('3 MB', _pdf(3 * 1024 * 1024), 'Ukuran berkas ini 3,0 MB'),
      ('bukan PDF', pngKecil, 'Berkas ini bukan PDF.'),
    ]) {
      testWidgets('PDF yang ditolak saat dipilih menyebut sebabnya dan menahan pengiriman: $nama (A-218)', (tester) async {
        final p = await pasangForm(tester, program: tanyaPdf, tambahan: [_pdfPalsu(data)]);
        await ketuk(tester, find.text('Pilih berkas'));
        expect(_diTanya('bukti', find.textContaining(sebab)), findsOneWidget);
        expect(find.textContaining('Akan diunggah'), findsNothing);
        await _lengkapiPeserta(tester);
        await kirim(tester);
        expect(_terkirim(p), isEmpty);
      });
    }

    testWidgets('PDF yang gagal dibaca perangkat memberi tahu (A-218)', (tester) async {
      await pasangForm(tester, program: tanyaPdf, tambahan: [pemilihPdfDaftarProvider.overrideWithValue(() async => throw StateError('isi tidak terbaca'))]);
      await ketuk(tester, find.text('Pilih berkas'));
      expect(tester.takeException(), isNull);
      expect(_diTanya('bukti', find.text(pesanBerkasTidakTerbaca)), findsOneWidget);
    });

    testWidgets('pengganti PDF yang ditolak hanya menjadi catatan: berkas sebelumnya tetap terkirim (A-218)', (tester) async {
      final benar = _pdf(80);
      final antrean = [BerkasPilihan(nama: 'benar.pdf', ukuran: 80, data: benar), BerkasPilihan(nama: 'besar.pdf', ukuran: 3 * 1024 * 1024)];
      final p = await pasangForm(tester, program: tanyaPdf, tambahan: [pemilihPdfDaftarProvider.overrideWithValue(() async => antrean.removeAt(0))]);
      await ketuk(tester, find.text('Pilih berkas'));
      await ketuk(tester, find.text('Ganti berkas'));
      final catatan = find.textContaining('Berkas sebelumnya tetap dipakai.');
      expect(tester.widget<Text>(catatan).data, startsWith('besar.pdf tidak dipakai. Ukuran berkas ini 3,0 MB'));
      expect(tester.widget<BlokPertanyaan>(find.byType(BlokPertanyaan)).salah, isFalse);
      await ketuk(tester, find.text('Batal pilih'));
      expect(catatan, findsNothing);
      expect(find.textContaining('Akan diunggah: benar.pdf'), findsOneWidget);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(((_payload(p)['berkas'] as Map)['bukti'] as Map)['nama'], 'benar.pdf');
    });

    testWidgets('berkas tersimpan: pengganti yang ditolak tidak menahan simpanan, kecuali berkasnya sudah ditandai hapus (A-218)', (tester) async {
      final opsional = _programTanya([_q('bukti', 'berkas', label: 'Bukti')]);
      var p = await pasangForm(tester, program: opsional, saya: _sayaBerberkas(), tambahan: [_pdfPalsu(pngKecil, nama: 'foto.png')]);
      await ketuk(tester, find.text('Ganti berkas'));
      expect(find.textContaining('foto.png tidak dipakai. Berkas ini bukan PDF.'), findsOneWidget);
      // Menandai hapus membuat kalimat "tetap dipakai" tidak benar lagi.
      await ketuk(tester, find.byKey(const ValueKey('hapus-berkas-bukti')));
      expect(find.textContaining('tetap dipakai'), findsNothing);
      await ketuk(tester, find.byKey(const ValueKey('batal-hapus-bukti')));
      await ketuk(tester, find.text('Ganti berkas'));
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(_payload(p).containsKey('berkas'), isFalse);
      expect(_payload(p).containsKey('hapusBerkas'), isFalse);

      p = await pasangForm(tester, program: opsional, saya: _sayaBerberkas(), tambahan: [_pdfPalsu(pngKecil, nama: 'foto.png')]);
      await ketuk(tester, find.byKey(const ValueKey('hapus-berkas-bukti')));
      await ketuk(tester, find.text('Pilih berkas'));
      expect(find.textContaining('tetap dipakai'), findsNothing);
      expect(_diTanya('bukti', find.textContaining('Berkas ini bukan PDF.')), findsOneWidget);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(_terkirim(p), isEmpty);
    });

    testWidgets('pengganti gambar yang ditolak hanya menjadi catatan (A-218)', (tester) async {
      final besar = Uint8List(Kontrak.batasJawabanBerkasMaksByte + 1);
      final hasil = [jpegKecil, besar];
      final p = await pasangForm(
        tester,
        program: tanyaGambar,
        tambahan: [
          pilihFotoPalsu(pngKecil, nama: 'layar.png'),
          siapkanFotoBersisiProvider.overrideWithValue((bytes, {required sisiMaks}) async => (bytes: hasil.removeAt(0), lebar: 720, tinggi: 960, tipe: 'image/jpeg')),
        ],
      );
      await ketuk(tester, find.text('Pilih gambar'));
      await ketuk(tester, find.text('Ganti gambar'));
      expect(find.text('$pesanGalatGambarDaftar Gambar sebelumnya tetap dipakai.'), findsOneWidget);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect((_payload(p)['berkas'] as Map).keys, ['layar']);
    });

    testWidgets('total berkas di atas 8 MB ditahan', (tester) async {
      final p = await pasangForm(
        tester,
        program: _programTanya([for (var i = 1; i <= 5; i++) _q('b$i', 'berkas', label: 'Berkas $i')]),
        tambahan: [_pdfPalsu(_pdf(Kontrak.batasJawabanBerkasMaksByte))],
      );
      for (var i = 1; i <= 5; i++) {
        await ketuk(tester, _diTanya('b$i', find.text('Pilih berkas')));
      }
      expect(find.text(pesanTotalBerkas), findsWidgets);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(_diRingkasan(pesanTotalBerkas), findsOneWidget);
      expect(_terkirim(p), isEmpty);
      _harusTerlihat(tester, find.text(pesanTotalBerkas).first);
    });

    testWidgets('kirim ulang tanpa memilih berkas baru: berkas tersimpan dipertahankan dan bisa dilihat', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..atur(Kontrak.callableDaftarProgram, {'status': 'diterima'})
        ..atur(
          Kontrak.callableAmbilFoto,
          {'nama': 'lama.pdf', 'tipe': 'application/pdf', 'base64': base64Encode(_pdf())},
          aksi: Kontrak.aksiAmbilFotoJawaban,
        );
      final p = await pasangForm(tester, program: tanyaPdf, saya: _sayaBerberkas(), fungsi: fungsi);
      expect(find.textContaining('Berkas sudah diunggah: lama.pdf'), findsOneWidget);
      await ketuk(tester, find.byKey(const ValueKey('lihat-berkas-bukti')));
      expect(find.text('lama.pdf berupa PDF. Unduh untuk membukanya.'), findsOneWidget);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoJawaban).single.data, {
        'aksi': Kontrak.aksiAmbilFotoJawaban,
        'programId': _pid,
        'qid': 'bukti',
      });
      await ketuk(tester, find.text('Tutup'));

      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(_payload(p).containsKey('berkas'), isFalse);
      expect(_payload(p).containsKey('isian'), isFalse);
      expect(find.text('Perubahan tersimpan'), findsWidgets);
    });

    testWidgets('mengganti berkas tersimpan: berkas baru yang dikirim', (tester) async {
      final data = _pdf(80);
      final p = await pasangForm(tester, program: tanyaPdf, saya: _sayaBerberkas(), tambahan: [_pdfPalsu(data, nama: 'baru.pdf')]);
      await ketuk(tester, find.text('Ganti berkas'));
      expect(find.byKey(const ValueKey('lihat-berkas-bukti')), findsNothing);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(((_payload(p)['berkas'] as Map)['bukti'] as Map)['nama'], 'baru.pdf');
    });

    final opsionalPdf = _programTanya([_q('bukti', 'berkas', label: 'Bukti')]);
    final hapus = find.byKey(const ValueKey('hapus-berkas-bukti'));
    final batalHapus = find.byKey(const ValueKey('batal-hapus-bukti'));

    testWidgets('berkas opsional tersimpan bisa dihapus: tanda bisa dibatalkan, lalu id-nya dikirim', (tester) async {
      final p = await pasangForm(tester, program: opsionalPdf, saya: _sayaBerberkas());
      expect(find.descendant(of: hapus, matching: find.text('Hapus berkas')), findsOneWidget);
      expect(batalHapus, findsNothing);

      await ketuk(tester, hapus);
      expect(find.text('Berkas lama.pdf akan dihapus saat kamu menyimpan.'), findsOneWidget);
      expect(find.byKey(const ValueKey('lihat-berkas-bukti')), findsNothing);
      expect(find.text('Pilih berkas'), findsOneWidget);
      expect(hapus, findsNothing);

      await ketuk(tester, batalHapus);
      expect(find.textContaining('Berkas sudah diunggah: lama.pdf'), findsOneWidget);
      expect(find.byKey(const ValueKey('lihat-berkas-bukti')), findsOneWidget);

      await ketuk(tester, hapus);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(_payload(p)['hapusBerkas'], ['bukti']);
      expect(_payload(p).containsKey('berkas'), isFalse);
      expect(find.text('Perubahan tersimpan'), findsWidgets);
    });

    testWidgets('Hapus draf juga membatalkan tanda hapus berkas dan berkas yang baru dipilih', (tester) async {
      for (final pilihBaru in [false, true]) {
        final p = await pasangForm(tester, program: opsionalPdf, saya: _sayaBerberkas(), tambahan: [_pdfPalsu(_pdf(80), nama: 'baru.pdf')]);
        await ketuk(tester, hapus);
        if (pilihBaru) await ketuk(tester, find.text('Pilih berkas'));
        await ketuk(tester, find.text('Hapus draf'));
        await tutupPesan(tester);
        expect(find.textContaining('Berkas sudah diunggah: lama.pdf'), findsOneWidget, reason: 'memilih berkas baru: $pilihBaru');

        await _lengkapiPeserta(tester);
        await kirim(tester);
        expect(_payload(p).containsKey('hapusBerkas'), isFalse, reason: 'memilih berkas baru: $pilihBaru');
        expect(_payload(p).containsKey('berkas'), isFalse, reason: 'memilih berkas baru: $pilihBaru');
      }
    });

    testWidgets('tanpa penghapusan kunci hapusBerkas tidak dikirim; pertanyaan wajib tidak punya tombol hapus', (tester) async {
      final p = await pasangForm(tester, program: tanyaPdf, saya: _sayaBerberkas());
      expect(hapus, findsNothing);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(_payload(p).containsKey('hapusBerkas'), isFalse);
    });

    testWidgets('berkas pengganti mengalahkan tanda hapus; membatalkan pilihan kembali ke tanda hapus', (tester) async {
      final p = await pasangForm(tester, program: opsionalPdf, saya: _sayaBerberkas(), tambahan: [_pdfPalsu(_pdf(80), nama: 'baru.pdf')]);
      await ketuk(tester, hapus);
      await ketuk(tester, find.text('Pilih berkas'));
      expect(find.textContaining('Akan diunggah: baru.pdf'), findsOneWidget);
      expect(batalHapus, findsNothing);
      await ketuk(tester, find.text('Batal pilih'));
      expect(find.text('Berkas lama.pdf akan dihapus saat kamu menyimpan.'), findsOneWidget);
      await ketuk(tester, find.text('Pilih berkas'));
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(((_payload(p)['berkas'] as Map)['bukti'] as Map)['nama'], 'baru.pdf');
      expect(_payload(p).containsKey('hapusBerkas'), isFalse);
    });

    testWidgets('gambar opsional tersimpan juga bisa dihapus; berkas yang jenisnya tidak cocok lagi tidak ditawarkan', (tester) async {
      final opsionalGambar = _programTanya([_q('bukti', 'gambar', label: 'Bukti')]);
      final p = await pasangForm(tester, program: opsionalGambar, saya: _sayaBerberkas(nama: 'lama.jpg', tipe: 'image/jpeg'));
      await ketuk(tester, hapus);
      expect(find.text('Gambar lama.jpg akan dihapus saat kamu menyimpan.'), findsOneWidget);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(_payload(p)['hapusBerkas'], ['bukti']);

      await pasangForm(tester, program: opsionalGambar, saya: _sayaBerberkas());
      expect(hapus, findsNothing);
    });
  });

  group('tanda merah', () {
    const teksPanjang = 'Ceritakan pengalamanmu mengajar, berorganisasi, atau menjadi relawan yang paling berkesan untukmu';
    final tigaJenis = _programTanya([
      _q('cerita', 'teks', label: 'Cerita', wajib: true, lain: {'maks': 300}),
      _q('pilih', 'pilihan', label: 'Pilih', wajib: true, lain: {'opsi': _opsi(3)}),
      _q('bukti', 'berkas', label: 'Bukti', wajib: true),
    ]);
    final wajibDiisi = find.text('Wajib diisi.');
    Finder diKotak(String kunci, Finder f) => find.descendant(of: find.byKey(ValueKey(kunci)), matching: f);
    bool kotakMerah(WidgetTester tester, String kunci) => tester.widget<CheckboxListTile>(diKotak(kunci, find.byType(CheckboxListTile))).isError;

    testWidgets('sebelum Kirim ditekan, satu isian yang disentuh tidak memerahkan isian lain', (tester) async {
      await pasangForm(tester, program: tigaJenis, tambahan: [_pdfPalsu(_pdf())]);
      void tanpaTanda(String sesudah) {
        expect(wajibDiisi, findsNothing, reason: sesudah);
        expect(find.textContaining('Pertanyaan "'), findsNothing, reason: sesudah);
        expect(find.text(pesanSemuaPersetujuan), findsNothing, reason: sesudah);
        for (final b in tester.widgetList<BlokPertanyaan>(find.byType(BlokPertanyaan))) {
          expect(b.salah, isFalse, reason: '$sesudah: ${b.label}');
        }
      }

      await _jawab(tester, 'cerita', 'a');
      await tester.pumpAndSettle();
      tanpaTanda('mengetik satu huruf');
      await _jawab(tester, 'cerita', '');
      await tester.pumpAndSettle();
      tanpaTanda('menghapus huruf itu');
      await ketuk(tester, find.text('Pilih berkas'));
      expect(find.textContaining('Akan diunggah: bukti.pdf'), findsOneWidget);
      tanpaTanda('memilih berkas');
      await centang(tester, 'setuju-data');
      await centang(tester, 'setuju-data');
      tanpaTanda('mencentang lalu melepas satu persetujuan');
    });

    testWidgets('yang langsung bertanda hanya berkas yang ditolak dan pengalaman yang terlalu panjang', (tester) async {
      await pasangForm(tester, program: tigaJenis, tambahan: [_pdfPalsu(pngKecil)]);
      await ketuk(tester, find.text('Pilih berkas'));
      expect(_diTanya('bukti', find.text(pesanBukanPdf)), findsOneWidget);
      expect(wajibDiisi, findsNothing);
      expect(find.text(pesanSemuaPersetujuan), findsNothing);

      await pasangForm(tester, peran: 'tentor');
      final panjang = find.textContaining('Pengalaman terlalu panjang');
      await isi(tester, 'isian-pengalaman', 'x' * (Kontrak.batasPengalamanMaks + 1));
      await tester.pumpAndSettle();
      expect(panjang, findsOneWidget);
      expect(find.text('Pilih 1 sampai 3 mapel.'), findsNothing);
      expect(find.text(pesanSemuaPersetujuan), findsNothing);
      await isi(tester, 'isian-pengalaman', 'x' * Kontrak.batasPengalamanMaks);
      await tester.pumpAndSettle();
      expect(panjang, findsNothing);
    });

    testWidgets('sesudah Kirim ditolak, tanda tiap isian mengikuti isiannya sendiri', (tester) async {
      await pasangForm(tester, program: tigaJenis, tambahan: [_pdfPalsu(_pdf())]);
      await kirim(tester);
      expect(wajibDiisi, findsNWidgets(3));
      for (final k in ['setuju-data', 'setuju-rekaman', 'setuju-kontrak']) {
        expect(diKotak(k, find.text(pesanSemuaPersetujuan)), findsOneWidget, reason: k);
        expect(kotakMerah(tester, k), isTrue, reason: k);
      }

      await _jawab(tester, 'cerita', 'Ceritaku');
      await tester.pumpAndSettle();
      expect(_diTanya('cerita', wajibDiisi), findsNothing);
      expect(wajibDiisi, findsNWidgets(2));
      await _jawab(tester, 'cerita', '');
      await tester.pumpAndSettle();
      expect(_diTanya('cerita', wajibDiisi), findsOneWidget);

      await ketuk(tester, _diTanya('pilih', find.text('Opsi 2')));
      expect(_diTanya('pilih', wajibDiisi), findsNothing);
      await ketuk(tester, find.text('Pilih berkas'));
      expect(_diTanya('bukti', wajibDiisi), findsNothing);
      await ketuk(tester, find.text('Batal pilih'));
      expect(_diTanya('bukti', wajibDiisi), findsOneWidget);

      await centang(tester, 'setuju-rekaman');
      expect(kotakMerah(tester, 'setuju-rekaman'), isFalse);
      expect(kotakMerah(tester, 'setuju-data'), isTrue);
      await centang(tester, 'setuju-rekaman');
      expect(diKotak('setuju-rekaman', find.text(pesanSemuaPersetujuan)), findsOneWidget);
      expect(kotakMerah(tester, 'setuju-rekaman'), isTrue);
    });

    testWidgets('melepas mapel terakhir sesudah Kirim memunculkan tandanya', (tester) async {
      await pasangForm(tester, peran: 'tentor');
      final mapel = find.descendant(of: find.byKey(const ValueKey('mapel-pk')), matching: find.byType(Checkbox));
      await ketuk(tester, mapel);
      await kirim(tester);
      expect(find.text('Pilih 1 sampai 3 mapel.'), findsNothing);
      await ketuk(tester, mapel);
      expect(find.text('Pilih 1 sampai 3 mapel.'), findsNWidgets(2), reason: 'di bawah daftarnya dan di ringkasan');
    });

    testWidgets('pembaca layar: galat pertama dibacakan satu kali saat Kirim, tidak pernah saat mengetik', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(supportsAnnounce: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await pasangForm(tester, program: tigaJenis);
      Future<void> ketikLaluHapus() async {
        await _jawab(tester, 'cerita', 'ab');
        await tester.pumpAndSettle();
        await _jawab(tester, 'cerita', '');
        await tester.pumpAndSettle();
      }

      await ketikLaluHapus();
      expect(tester.takeAnnouncements(), isEmpty, reason: 'sebelum Kirim');
      await kirim(tester);
      expect([for (final a in tester.takeAnnouncements()) a.message], ['Pertanyaan "Cerita" wajib diisi.']);
      expect(tester.widget<Spanduk>(find.byKey(const ValueKey('ringkasan-galat'))).umumkan, isFalse, reason: 'jumlahnya sudah dibacakan pesan bawah');
      await ketikLaluHapus();
      expect(tester.takeAnnouncements(), isEmpty, reason: 'sesudah Kirim');
    });

    testWidgets('di bawah isian hanya tertulis apa yang salah; ringkasan menyebut pertanyaannya', (tester) async {
      await pasangForm(
        tester,
        program: _programTanya([
          _q('t', 'teks', label: teksPanjang, wajib: true),
          _q('p', 'pilihan', label: 'Memilih apa', wajib: true, lain: {'opsi': _opsi(2)}),
          _q('b', 'berkas', label: 'Mengunggah apa', wajib: true),
        ]),
      );
      await kirim(tester);
      for (final (id, label) in [('t', teksPanjang), ('p', 'Memilih apa'), ('b', 'Mengunggah apa')]) {
        expect(_diTanya(id, wajibDiisi), findsOneWidget, reason: id);
        expect(_diTanya(id, find.textContaining('Pertanyaan "')), findsNothing, reason: id);
        expect(_diRingkasan('Pertanyaan "$label" wajib diisi.'), findsOneWidget, reason: id);
      }
      expect(paragraf(tester, _diTanya('t', wajibDiisi)).didExceedMaxLines, isFalse);

      // Batasnya diperkecil panitia sesudah jawabannya tersimpan.
      final saya = pendaftarContoh(nama: 'peserta di bawah 18 dengan izin orang tua');
      await pasangForm(tester, saya: saya, program: _programTanya([_q('motivasi', 'teks', label: teksPanjang, lain: {'maks': 20})]));
      await kirim(tester);
      expect(_diTanya('motivasi', find.text('Maksimal 20 karakter.')), findsOneWidget);
      expect(_diRingkasan('Jawaban "$teksPanjang" maksimal 20 karakter.'), findsOneWidget);
    });
  });

  group('layar menuju isian yang salah', () {
    testWidgets('di bawah 18 tahun, hanya izin orang tua yang terlewat: kotaknya terlihat dan merah', (tester) async {
      await pasangForm(tester, pengguna: penggunaLengkap(tanggalLahir: '2010-05-17'));
      await _lengkapiPeserta(tester);
      await ketuk(tester, find.byKey(const ValueKey('tombol-kirim')));
      final kotak = find.byKey(const ValueKey('setuju-izin-orang-tua'));
      final galat = find.descendant(of: kotak, matching: find.text(pesanIzinOrangTua));
      expect(find.byType(SnackBar), findsOneWidget);
      _harusTerlihat(tester, find.descendant(of: kotak, matching: find.text(TeksPersetujuan.izinOrangTuaJudul)));
      _harusTerlihat(tester, find.descendant(of: kotak, matching: find.byType(Checkbox)));
      _harusTerlihat(tester, galat);
      expect(tester.getRect(galat).top, lessThan(tester.getRect(find.text(TeksPersetujuan.izinOrangTua)).top), reason: 'sebelum paragrafnya');
      for (final (k, merah) in [('setuju-izin-orang-tua', true), ('setuju-data', false), ('setuju-rekaman', false), ('setuju-kontrak', false)]) {
        final centang = tester.widget<CheckboxListTile>(find.descendant(of: find.byKey(ValueKey(k)), matching: find.byType(CheckboxListTile)));
        expect(centang.isError, merah, reason: k);
      }
    });

    testWidgets('pertanyaan ke-10 dari 15 kosong: labelnya di dekat tepi atas layar, dan hanya itu yang merah', (tester) async {
      await pasangForm(
        tester,
        program: _programTanya([for (var i = 1; i <= 15; i++) _q('t$i', 'teks', label: 'Tanya $i', wajib: true, lain: {'maks': 100})]),
      );
      for (var i = 1; i <= 15; i++) {
        if (i != 10) await _jawab(tester, 't$i', 'Jawaban $i');
      }
      await _lengkapiPeserta(tester);
      await ketuk(tester, find.byKey(const ValueKey('tombol-kirim')));
      expect(tester.getRect(find.text('Tanya 10\u00A0*')).top - tester.getRect(find.byType(Scrollable).first).top, inInclusiveRange(0, 200));
      expect([for (final b in tester.widgetList<BlokPertanyaan>(find.byType(BlokPertanyaan))) if (b.salah) b.label], ['Tanya 10']);
    });

    testWidgets('profil belum lengkap: spanduk dan tombol ke Profil terlihat', (tester) async {
      await pasangForm(tester, pengguna: penggunaLengkap(kota: ''));
      await _lengkapiPeserta(tester);
      await ketuk(tester, find.byKey(const ValueKey('tombol-kirim')));
      _harusTerlihat(tester, find.byKey(const ValueKey('akun-belum-lengkap')));
      _harusTerlihat(tester, find.byKey(const ValueKey('tombol-lengkapi-profil')));
    });

    testWidgets('pesan bawah menyebut jumlahnya dan tombol yang sedang tampil', (tester) async {
      final tombol = find.byKey(const ValueKey('tombol-kirim'));
      String pesan() => tester.widget<Text>(find.descendant(of: find.byType(SnackBar), matching: find.byType(Text)).first).data!;

      await pasangForm(tester, pengguna: penggunaLengkap(kota: ''));
      await ketuk(tester, tombol);
      expect(pesan(), 'Ada 2 isian yang perlu diperbaiki. Daftarnya ada di atas tombol Kirim pendaftaran.');

      await pasangForm(tester, saya: pendaftarContoh(nama: _kasusDewasa));
      await ketuk(tester, tombol);
      expect(pesan(), 'Ada 1 isian yang perlu diperbaiki. Daftarnya ada di atas tombol Simpan perubahan.');

      await pasangForm(tester, program: seminarDaftar());
      await ketuk(tester, tombol);
      expect(pesan(), 'Ada 1 isian yang perlu diperbaiki. Daftarnya ada di atas tombol Daftar seminar.');
    });
  });

  group('galat server', () {
    FakeFungsiBimbel gagal(String pesan) => FakeFungsiBimbel()..aturGalat(Kontrak.callableDaftarProgram, GalatBimbel(kode: 'failed-precondition', pesan: pesan));

    testWidgets('kuota penuh: pesan server dan tombol ke program lain', (tester) async {
      final p = await pasangForm(tester, fungsi: gagal('Kuota pendaftaran sudah penuh.'));
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(find.byKey(const ValueKey('galat-server')), findsOneWidget);
      expect(find.text('Kirim pendaftaran'), findsOneWidget);
      await tutupPesan(tester);
      p.repo.isiProgramTerbit([]);
      await ketuk(tester, find.text('Lihat program lain'));
      expect(p.lokasi, '/daftar');
    });

    testWidgets('galat tentang profil menawarkan Buka profil', (tester) async {
      final p = await pasangForm(tester, fungsi: gagal('Lengkapi profil terlebih dahulu.'));
      await _lengkapiPeserta(tester);
      await kirim(tester);
      await tutupPesan(tester);
      await ketuk(tester, find.descendant(of: find.byKey(const ValueKey('galat-server')), matching: find.text('Buka profil')));
      expect(p.lokasi, '/profil');
    });

    testWidgets('masih terdaftar di program lain: tombol ke beranda', (tester) async {
      final p = await pasangForm(tester, fungsi: gagal('Kamu masih terdaftar di program lain: Bimbel Lama.'));
      await _lengkapiPeserta(tester);
      await kirim(tester);
      await tutupPesan(tester);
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
      expect(tester.widget<FilledButton>(find.byKey(const ValueKey('tombol-kirim'))).onPressed, isNull);
      tahan.complete({'status': 'menunggu'});
      await tester.pumpAndSettle();
      expect(find.text('Pendaftaranmu terkirim'), findsOneWidget);
      expect(fungsi.panggilanUntuk(Kontrak.callableDaftarProgram), hasLength(1));
    });
  });

  group('seminar', () {
    Future<Pasangan> pasangSeminar(WidgetTester tester, ProgramBimbel seminar, {Pengguna? pengguna, String peran = 'peserta'}) {
      final repo = FakeRepoBimbel()
        ..isiProgram(seminar.id, seminar)
        ..isiPendaftarSaya(seminar.id, uidPesertaContoh, null);
      return pasangDaftar(
        tester,
        lokasi: '/program/${seminar.id}/daftar/$peran',
        repo: repo,
        fungsi: FakeFungsiBimbel()..atur(Kontrak.callableDaftarProgram, {'status': 'diterima'}),
        pengguna: pengguna,
      );
    }

    testWidgets('pertanyaan seminar tampil; yang dikirim persetujuan data dan jawaban', (tester) async {
      final seminar = seminarDaftar(
        timpa: {
          'pendaftaran': {
            'peserta': {'info': '', 'pertanyaan': [_q('asal', 'teks', label: 'Asal info', wajib: true)], 'jenjang': ['sma']},
          },
        },
      );
      final p = await pasangSeminar(tester, seminar);
      expect(find.text('Daftar seminar'), findsWidgets);
      expect(find.text('Pertanyaan dari panitia'), findsWidgets);
      expect(find.byKey(const ValueKey('setuju-rekaman')), findsNothing);
      expect(find.byKey(const ValueKey('setuju-kontrak')), findsNothing);
      await _jawab(tester, 'asal', 'Poster');
      await centang(tester, 'setuju-data');
      await kirim(tester);
      expect(_payload(p), {
        'programId': seminar.id,
        'peran': 'peserta',
        'data': {
          'setuju': {'data': true, 'versi': Kontrak.versiKebijakan},
        },
        'isian': {
          'asal': {'teks': 'Poster'},
        },
      });
      expect(find.textContaining('Sampai jumpa di acara'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tombol-lanjut')));
      await tester.pumpAndSettle();
      expect(p.lokasi, '/program/${seminar.id}');
    });

    testWidgets('seminar bukan untuk tentor', (tester) async {
      await pasangSeminar(tester, seminarDaftar(), peran: 'tentor');
      expect(find.text('Seminar hanya untuk peserta'), findsOneWidget);
      expect(find.byKey(const ValueKey('tombol-kirim')), findsNothing);
    });
  });

  group('mode ubah', () {
    testWidgets('jawaban dari pendaftaran, data akun dari profil, persetujuan diminta lagi', (tester) async {
      final saya = pendaftarContoh(nama: 'peserta di bawah 18 dengan izin orang tua');
      final p = await pasangForm(tester, saya: saya, program: _programTanya([_q('motivasi', 'teks', lain: {'maks': 300})]));
      expect(find.text('Perbarui pendaftaran'), findsOneWidget);
      expect(find.text('Simpan perubahan'), findsOneWidget);
      expect(_diBaris('nama', 'Rani Contoh'), findsOneWidget);
      expect(find.text('Siti Aminah'), findsNothing);
      expect(_isiJawaban(tester, 'motivasi'), startsWith('Saya ingin belajar bersama'));
      await kirim(tester);
      expect(_diRingkasan(pesanSemuaPersetujuan), findsOneWidget);
      expect(_terkirim(p), isEmpty);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(_terkirim(p), hasLength(1));
      expect(find.textContaining('Datamu sudah diperbarui'), findsOneWidget);
    });

    testWidgets('kuota penuh: data tetap bisa diubah, tanpa tulisan kuota penuh', (tester) async {
      for (final program in [programDaftar(timpa: {'jumlahPendaftar': 200}), seminarDaftar(timpa: {'kuota': 3})]) {
        await pasangForm(tester, program: program, saya: pendaftarContoh(nama: _kasusDewasa));
        expect(find.text('Simpan perubahan'), findsOneWidget, reason: program.judul);
        expect(find.textContaining('Kuota'), findsNothing, reason: program.judul);
        expect(find.textContaining('Dibuka sampai'), findsOneWidget, reason: program.judul);
      }
    });

    testWidgets('pendaftarannya ternyata sudah dihapus: formulir baru yang kosong, dan ketikannya tetap ada (A7-u02)', (tester) async {
      for (final diketik in [false, true]) {
        // Yang datang lebih dulu salinan di browser, lalu server menjawab bahwa pendaftarannya sudah tidak ada.
        final saya = pendaftarContoh(nama: 'peserta di bawah 18 dengan izin orang tua');
        final p = await pasangForm(tester, saya: saya, program: _programTanya([_q('motivasi', 'teks', lain: {'maks': 300})]));
        expect(find.text('Perbarui pendaftaran'), findsOneWidget);
        if (diketik) await _jawab(tester, 'motivasi', 'Tulisan baru');
        p.repo.isiPendaftarSaya(_pid, uidPesertaContoh, null);
        await tester.pumpAndSettle();
        expect(find.text('Perbarui pendaftaran'), findsNothing);
        expect(find.text('Simpan perubahan'), findsNothing);
        expect(find.text('Kirim pendaftaran'), findsOneWidget);
        expect(_isiJawaban(tester, 'motivasi'), diketik ? 'Tulisan baru' : '');
      }
    });

    testWidgets('judul tetap seperti semula setelah pendaftaran baru terkirim', (tester) async {
      final p = await pasangForm(tester);
      await _lengkapiPeserta(tester);
      await kirim(tester);
      p.repo.isiPendaftarSaya(_pid, uidPesertaContoh, pendaftarContoh(nama: _kasusDewasa));
      await tester.pumpAndSettle();
      expect(find.text('Pendaftaranmu terkirim'), findsOneWidget);
      expect(find.text('Perubahan tersimpan'), findsNothing);
    });

    group('izin tampil di tim pengajar', () {
      // Bicara tentang izinnya, bukan tentang nama yang sedang tampil: yang masih menunggu belum ada di tim mana pun.
      const pernahLengkap = 'Sebelumnya kamu mengizinkan nama lengkapmu tampil. Centang lagi bila ingin tetap begitu.';
      const jadiSingkat = 'Yang boleh tampil di tim pengajar sekarang hanya nama depan dan inisialmu.';
      const jadiLengkap = 'Yang boleh tampil di tim pengajar sekarang nama lengkapmu.';

      /// Tentor dengan izin tampil [izin] di pendaftaran yang tersimpan.
      PendaftarProgram tentor({required bool izin, String status = 'diterima'}) {
        final kasus = kasusSah('pendaftar').firstWhere((k) => k.nama == 'tentor menunggu');
        final data = Map<String, Object?>.from(kasus.data['data']! as Map);
        data['setuju'] = {...data['setuju']! as Map, 'tampilTim': izin};
        return PendaftarProgram.dariMap(uidPesertaContoh, {...kasus.data, 'status': status, 'data': data}, programIdInduk: idProgramContoh);
      }

      bool dicentang(WidgetTester tester) =>
          tester.widget<CheckboxListTile>(find.descendant(of: find.byKey(const ValueKey('setuju-tampil-tim')), matching: find.byType(CheckboxListTile))).value!;

      Future<void> simpan(WidgetTester tester, {required bool izin}) async {
        await centang(tester, 'setuju-data');
        await centang(tester, 'setuju-rekaman');
        await centang(tester, 'setuju-kesanggupan');
        if (izin) await centang(tester, 'setuju-tampil-tim');
        await kirim(tester);
        expect(find.textContaining('Datamu sudah diperbarui'), findsOneWidget);
      }

      for (final status in ['diterima', 'menunggu']) {
        testWidgets('$status: izin yang sudah diberikan disebut, dan izin yang berubah disebut sesudah menyimpan', (tester) async {
          await pasangForm(tester, peran: 'tentor', saya: tentor(izin: true, status: status));
          expect(dicentang(tester), isFalse, reason: 'persetujuan tidak pernah dicentang sendiri');
          expect(find.text(pernahLengkap), findsOneWidget);
          await simpan(tester, izin: false);
          expect(find.textContaining(jadiSingkat), findsOneWidget);
        });
      }

      testWidgets('izin yang diberikan lagi: tidak ada yang berubah', (tester) async {
        await pasangForm(tester, peran: 'tentor', saya: tentor(izin: true));
        await simpan(tester, izin: true);
        expect(find.textContaining('tampil di tim pengajar'), findsNothing);
      });

      testWidgets('izin yang belum pernah diberikan', (tester) async {
        await pasangForm(tester, peran: 'tentor', saya: tentor(izin: false));
        expect(find.text(pernahLengkap), findsNothing);
        await simpan(tester, izin: true);
        expect(find.textContaining(jadiLengkap), findsOneWidget);
      });
    });

    testWidgets('mengubah staf: mapel dan pengalaman diisi dari pendaftaran', (tester) async {
      final p = await pasangForm(tester, peran: 'tentor', saya: pendaftarContoh(nama: 'tentor menunggu'));
      expect(tester.widget<CheckboxListTile>(find.byKey(const ValueKey('mapel-pk'))).value, isTrue);
      expect(tester.widget<CheckboxListTile>(find.byKey(const ValueKey('mapel-pu'))).value, isFalse);
      expect(tester.widget<Label>(find.byKey(const ValueKey('nomor-mapel-pk'))).teks, 'Pilihan 1');
      expect(tester.widget<Label>(find.byKey(const ValueKey('nomor-mapel-pm'))).teks, 'Pilihan 2');
      await centang(tester, 'setuju-data');
      await centang(tester, 'setuju-rekaman');
      await centang(tester, 'setuju-kesanggupan');
      await kirim(tester);
      final data = _payload(p)['data'] as Map;
      expect(data['pilihanMapel'], ['pk', 'pm']);
      expect(data['pengalaman'], 'Pernah mengajar privat dua tahun.');
    });

    group('mapel yang sudah dihapus panitia', () {
      const hilang = 'Mapel yang pernah kamu pilih sudah tidak ada di program ini.';

      Future<List<Object?>> mapelTerkirim(WidgetTester tester, Pasangan p) async {
        await centang(tester, 'setuju-data');
        await centang(tester, 'setuju-rekaman');
        await centang(tester, 'setuju-kesanggupan');
        await kirim(tester);
        return (_payload(p)['data'] as Map)['pilihanMapel'] as List;
      }

      testWidgets('dibuang dari isian dengan pemberitahuan sampai pilihannya diubah; sisanya tersimpan', (tester) async {
        final p = await pasangForm(tester, peran: 'tentor', saya: pendaftarContoh(nama: 'tentor menunggu'), program: _programTanpaMapel('pk'));
        expect(find.text(hilang), findsOneWidget);
        expect(tester.widget<Label>(find.byKey(const ValueKey('nomor-mapel-pm'))).teks, 'Pilihan 1');
        await isi(tester, 'isian-pengalaman', 'Pernah mengajar privat tiga tahun.');
        expect(find.text(hilang), findsOneWidget, reason: 'isian lain tidak menghilangkannya');
        await centang(tester, 'mapel-pu');
        expect(find.text(hilang), findsNothing);
        expect(await mapelTerkirim(tester, p), ['pm', 'pu']);
      });

      testWidgets('dihapus selama formulir terbuka: hasilnya sama', (tester) async {
        final p = await pasangForm(tester, peran: 'tentor', saya: pendaftarContoh(nama: 'tentor menunggu'));
        expect(find.text(hilang), findsNothing);
        p.repo.isiProgram(_pid, _programTanpaMapel('pk'));
        await tester.pumpAndSettle();
        expect(find.text(hilang), findsOneWidget);
        expect(await mapelTerkirim(tester, p), ['pm']);
      });

      testWidgets('dari draf: diberi tahu juga', (tester) async {
        final draf = PenyimpanDrafMemori({
          kunciDrafForm(uid: uidPesertaContoh, programId: _pid, peran: 'tentor'): jsonEncode({
            'v': 2,
            't': waktuBuka.millisecondsSinceEpoch,
            'mapel': ['pk'],
          }),
        });
        await pasangForm(tester, peran: 'tentor', program: _programTanpaMapel('pk'), draf: draf);
        expect(find.text(hilang), findsOneWidget);
        expect(find.textContaining('Pilihan 1'), findsOneWidget, reason: 'hanya keterangan urutan pilihan; tidak ada mapel yang terpilih');
      });
    });

    testWidgets('ditolak: alasan tampil, tanpa tombol kirim, dan foto tidak dimuat', (tester) async {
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
      expect(p.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto), isEmpty);
    });

  });

  group('sudah mendaftar dengan peran lain', () {
    void tanpaFormulir() {
      expect(find.text('Kamu sudah mendaftar sebagai tentor'), findsOneWidget);
      expect(find.byKey(const ValueKey('tombol-kirim')), findsNothing);
      expect(find.textContaining('ubungi panitia'), findsNothing, reason: 'panitia tidak punya tombol ganti peran');
    }

    void tanpaJalanGanti() {
      tanpaFormulir();
      expect(find.text('Ke beranda'), findsOneWidget);
      expect(find.text('Buka pendaftaranku'), findsNothing);
      expect(find.text('Buka Data saya'), findsNothing);
    }

    testWidgets('masih menunggu: diarahkan membatalkan di halaman program', (tester) async {
      final p = await pasangForm(tester, saya: pendaftarStatus('menunggu', peran: 'tentor'));
      tanpaFormulir();
      expect(find.textContaining('batalkan dulu pendaftaran ini, lalu daftar lagi sebagai peserta'), findsOneWidget);
      await ketuk(tester, find.text('Buka pendaftaranku'));
      expect(p.lokasi, '/program/$_pid');
      expect(find.text('Batalkan pendaftaran'), findsOneWidget);
    });

    testWidgets('sudah diterima: diarahkan keluar lewat Data saya, dengan akibatnya', (tester) async {
      final p = await pasangForm(tester, saya: pendaftarStatus('diterima', peran: 'tentor'));
      tanpaFormulir();
      // Sesudah keluar, Data saya membuka daftar program, bukan formulir ini: langkah berikutnya harus sudah tertulis di sini.
      expect(find.textContaining('keluar dulu dari program lewat Data saya, lalu daftar lagi sebagai peserta. Semua datamu di program ini ikut terhapus.'), findsOneWidget);
      expect(find.text('Ke beranda'), findsOneWidget);
      await ketuk(tester, find.text('Buka Data saya'));
      expect(p.lokasi, '/data-saya');
      // Tidak jadi keluar: tombol kembali membawa ke halaman ini lagi.
      p.router.pop();
      await tester.pumpAndSettle();
      tanpaFormulir();
    });

    testWidgets('pendaftaran peran tujuan tidak dibuka: tidak disuruh batal atau keluar', (tester) async {
      for (final (sekarang, timpa) in [
        (waktuSebelumBuka, const <String, Object?>{}),
        (waktuSesudahTutup, const <String, Object?>{}),
        (waktuBuka, const <String, Object?>{'status': 'selesai'}),
      ]) {
        for (final status in ['menunggu', 'diterima']) {
          await pasangForm(tester, sekarang: sekarang, program: programDaftar(timpa: timpa), saya: pendaftarStatus(status, peran: 'tentor'));
          tanpaJalanGanti();
          expect(find.textContaining('pendaftaran peserta sedang tidak dibuka'), findsOneWidget);
        }
      }
    });

    testWidgets('kuota peran tujuan penuh atau statusnya tidak diterima: tidak disuruh batal, dengan sebabnya', (tester) async {
      await pasangForm(tester, program: programDaftar(timpa: {'jumlahPendaftar': 200}), saya: pendaftarStatus('menunggu', peran: 'tentor'));
      tanpaJalanGanti();
      expect(find.textContaining('kuota peserta sudah penuh'), findsOneWidget);

      await pasangForm(tester, pengguna: penggunaLengkap(jenjang: _s1), saya: pendaftarStatus('menunggu', peran: 'tentor'));
      tanpaJalanGanti();
      expect(find.textContaining('Pendaftaran peserta hanya untuk Siswa SMA, Gap Year. Status di profilmu: Mahasiswa/Lulusan S1.'), findsOneWidget);
    });

    testWidgets('ditolak: kartu statusnya, bukan ajakan ganti peran', (tester) async {
      await pasangForm(tester, saya: pendaftarStatus('ditolak', peran: 'tentor', catatan: 'Berkas belum lengkap.'));
      expect(find.text('Tidak diterima'), findsOneWidget);
      expect(find.text('Catatan panitia: Berkas belum lengkap.'), findsOneWidget);
      expect(find.text('Kamu sudah mendaftar sebagai tentor'), findsNothing);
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

    group('masih terdaftar di bimbel lain', () {
      const judulBlok = 'Kamu masih terdaftar di Bimbel Lama';
      final tujuan = programDaftar(id: 'prog-baru', timpa: {'judul': 'Bimbel Baru'});

      /// Anggota "Bimbel Lama" ([lama] menimpa kolomnya; null = programnya tidak terbaca) membuka formulir [program].
      Future<Pasangan> pasangAnggota(WidgetTester tester, ProgramBimbel program, {Map<String, Object?>? lama = const {}, DateTime? sekarang, Pengguna? pengguna}) {
        final repo = FakeRepoBimbel()
          ..isiKeanggotaan(uidPesertaContoh, keanggotaanPesertaContoh())
          ..isiProgram(program.id, program)
          ..isiPendaftarSaya(program.id, uidPesertaContoh, null);
        if (lama == null) {
          repo.isiProgram(_pid, null);
        } else {
          repo.isiProgram(_pid, programDaftar(timpa: {'judul': 'Bimbel Lama', ...lama}));
        }
        return pasangDaftar(tester, lokasi: '/program/${program.id}/daftar/peserta', repo: repo, sekarang: sekarang, pengguna: pengguna);
      }

      testWidgets('diberi tahu sebelum mengisi apa pun, dengan jalan ke Data saya', (tester) async {
        final p = await pasangAnggota(tester, tujuan);
        expect(find.text(judulBlok), findsOneWidget);
        expect(find.textContaining('Untuk pindah, keluar dulu dari program itu di Data saya.'), findsOneWidget);
        expect(find.byKey(const ValueKey('tombol-kirim')), findsNothing);
        expect(find.text('Ke beranda'), findsOneWidget);
        await ketuk(tester, find.text('Buka Data saya'));
        expect(p.lokasi, '/data-saya');
      });

      testWidgets('program lamanya sudah berakhir atau tidak terbaca, atau yang dibuka seminar: formulir tampil', (tester) async {
        for (final (program, lama) in [(tujuan, <String, Object?>{'status': 'selesai'}), (tujuan, null), (seminarDaftar(), <String, Object?>{})]) {
          await pasangAnggota(tester, program, lama: lama);
          expect(find.text(judulBlok), findsNothing, reason: '${program.judul}, lama: $lama');
          expect(find.byKey(const ValueKey('tombol-kirim')), findsOneWidget, reason: '${program.judul}, lama: $lama');
        }
      });

      testWidgets('program lamanya sudah berakhir: diberi tahu apa yang berpindah, tepat sebelum mengirim (A-199)', (tester) async {
        final spanduk = find.byKey(const ValueKey('spanduk-pindah-program'));
        await pasangAnggota(tester, tujuan, lama: const {'status': 'selesai'});
        expect(
          find.descendant(
            of: spanduk,
            matching: find.text(
              'Sesudah mendaftar, beranda, jadwal, peringkat, dan perpustakaanmu berpindah ke program ini. '
              'Peringkat akhir dan perpustakaan Bimbel Lama tetap bisa dibuka dari halaman programnya.',
            ),
          ),
          findsOneWidget,
        );
        expect(tester.getBottomLeft(spanduk).dy, lessThan(tester.getTopLeft(find.byKey(const ValueKey('tombol-kirim'))).dy));
        // Program lama yang tidak terbaca tidak punya halaman, dan seminar tidak memindahkan keanggotaan.
        for (final (program, lama) in [(tujuan, null), (seminarDaftar(), <String, Object?>{'status': 'selesai'})]) {
          await pasangAnggota(tester, program, lama: lama);
          expect(find.byKey(const ValueKey('tombol-kirim')), findsOneWidget);
          expect(spanduk, findsNothing, reason: '${program.judul}, lama: $lama');
        }
      });

      testWidgets('tidak disuruh keluar bila di program yang dituju tetap tidak bisa mendaftar', (tester) async {
        await pasangAnggota(tester, tujuan, sekarang: waktuSesudahTutup);
        expect(find.text('Pendaftaran peserta sudah ditutup'), findsOneWidget);
        await pasangAnggota(tester, tujuan, pengguna: penggunaLengkap(jenjang: _s1));
        expect(find.text('Pendaftaran ini bukan untuk statusmu'), findsOneWidget);
        expect(find.textContaining('keluar dulu'), findsNothing);
      });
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

    testWidgets('jawaban dipulihkan dan draf bisa dihapus', (tester) async {
      final draf = PenyimpanDrafMemori({
        kunci: jsonEncode({
          'v': 2,
          'teks': {'asal': 'Poster di sekolah'},
        }),
      });
      await pasangForm(tester, draf: draf);
      expect(_isiJawaban(tester, 'asal'), 'Poster di sekolah');
      expect(find.byKey(const ValueKey('banner-draf')), findsOneWidget);
      await ketuk(tester, find.text('Hapus draf'));
      expect(find.byKey(const ValueKey('banner-draf')), findsNothing);
      expect(draf.isi.containsKey(kunci), isFalse);
    });

    testWidgets('mengetik menyimpan jawaban saja; berhasil kirim menghapusnya', (tester) async {
      final draf = PenyimpanDrafMemori();
      await pasangForm(tester, draf: draf);
      expect(draf.isi, isEmpty);
      await _jawab(tester, 'asal', 'Sedang kuketik');
      final mentah = draf.isi[kunci]!;
      expect(((jsonDecode(mentah) as Map)['teks'] as Map)['asal'], 'Sedang kuketik');
      for (final terlarang in ['base64', 'setuju', 'foto', 'Rani', 'izinOrangTua']) {
        expect(mentah.contains(terlarang), isFalse, reason: terlarang);
      }
      await _lengkapiPeserta(tester);
      await kirim(tester);
      expect(find.text('Pendaftaranmu terkirim'), findsOneWidget);
      expect(draf.isi.containsKey(kunci), isFalse);
    });

    testWidgets('draf rusak, bentuk lama, atau milik peran lain diabaikan tanpa galat', (tester) async {
      for (final draf in [
        PenyimpanDrafMemori({kunci: '{bukan json'}),
        PenyimpanDrafMemori({
          kunci: jsonEncode({
            'v': 1,
            'tambahan': {'asal': 'Lama'},
          }),
        }),
        PenyimpanDrafMemori({
          kunciDrafForm(uid: uidPesertaContoh, programId: _pid, peran: 'tentor'): jsonEncode({
            'v': 2,
            'teks': {'asal': 'Milik tentor'},
          }),
        }),
      ]) {
        await pasangForm(tester, draf: draf);
        expect(_isiJawaban(tester, 'asal'), isEmpty);
        expect(find.byKey(const ValueKey('banner-draf')), findsNothing);
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('ukuran layar dan skala teks', () {
    final programPenuh = _programTanya([
      _q('cerita', 'teks', label: 'Ceritakan dirimu', wajib: true, lain: {'maks': 3000, 'keterangan': 'Lihat https://contoh.id/panduan'}),
      _q('radio', 'pilihan', label: 'Pilih satu', wajib: true, lain: {'opsi': _opsi(3)}),
      _q('daftar', 'pilihan', label: 'Pilih dari daftar', wajib: true, lain: {'opsi': _opsi(8)}),
      _q('layar', 'gambar', label: 'Tangkapan layar', wajib: true),
      _q('bukti', 'berkas', label: 'Bukti', wajib: true),
    ]);

    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        final nama = '${lebar.toInt()}x${tinggi.toInt()} skala $skala';
        testWidgets('semua jenis pertanyaan, di bawah 18, profil belum lengkap: $nama', (tester) async {
          await pasangForm(
            tester,
            program: programPenuh,
            pengguna: penggunaLengkap(tanggalLahir: '2010-05-17', kota: '', adaFoto: false),
            fotoAkun: fotoAkunKosong,
            lebar: lebar,
            tinggi: tinggi,
            skala: skala,
          );
          await kirim(tester);
          expect(find.byKey(const ValueKey('ringkasan-galat')), findsOneWidget);
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Bimbel UTBK Angkatan Contoh',
            'Data dari profil',
            'Ubah di profil',
            pesanProfilBelumLengkap,
            'Lengkapi di profil',
            'Pertanyaan dari panitia',
            'Ceritakan dirimu\u00A0*',
            'Pilih gambar',
            'Pilih berkas',
            'Persetujuan',
            'Kirim pendaftaran',
          ]));
        });
        testWidgets('tentor dengan galat: $nama', (tester) async {
          await pasangForm(tester, peran: 'tentor', lebar: lebar, tinggi: tinggi, skala: skala);
          await kirim(tester);
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Data dari profil',
            'Mapel dan pengalaman',
            'Penalaran Matematika',
            'Pilih 1 sampai 3 mapel.',
            'Persetujuan',
            'Kirim pendaftaran',
          ]));
        });
        testWidgets('jenjang ditolak dan mode ubah: $nama', (tester) async {
          await pasangForm(tester, pengguna: penggunaLengkap(jenjang: _s1), lebar: lebar, tinggi: tinggi, skala: skala);
          final a = await telusuriSemua(tester);
          expect(a.teks, containsAll(['Pendaftaran ini bukan untuk statusmu', 'Buka profil', 'Lihat program lain']));
          await pasangForm(tester, saya: pendaftarStatus('diterima', peran: 'tentor'), lebar: lebar, tinggi: tinggi, skala: skala);
          final c = await telusuriSemua(tester);
          expect(c.teks, containsAll(['Kamu sudah mendaftar sebagai tentor', 'Buka Data saya', 'Ke beranda']));
          await pasangForm(tester, saya: _sayaBerberkas(), program: programPenuh, lebar: lebar, tinggi: tinggi, skala: skala);
          final b = await telusuriSemua(tester);
          expect(b.teks, containsAll(['Diterima', 'Data dari profil', 'Lihat berkas', 'Simpan perubahan']));
        });
      }
    }
  });
}
