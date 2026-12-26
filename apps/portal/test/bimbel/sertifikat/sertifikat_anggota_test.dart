import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_kabar.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/bimbel/model_sertifikat.dart';
import 'package:portal/data/bimbel/providers_kabar.dart' show menitKabarProvider;
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart' show penggunaProvider;
import 'package:portal/halaman/bimbel/sertifikat/halaman_sertifikat.dart';
import 'package:portal/halaman/bimbel/sertifikat/halaman_verifikasi.dart';
import 'package:portal/halaman/kabar/penjaga_kabar.dart';
import 'package:portal/konfigurasi.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/rute_bimbel/rute_path.dart';
import 'package:portal/util/bimbel/sertifikat.dart';
import 'package:portal/widget/bilah_atas.dart';
import 'package:portal/widget/bimbel/bersama/provider_bersama.dart' show pembukaTautanProvider;
import 'package:portal/widget/merek.dart';

import '../bantu/bantu_telusur.dart';
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fake_repo_sertifikat.dart';
import '../bantu/fixture_bimbel.dart';
import '../bersama/bantu_bersama.dart' show aturLayar, siapkanLokal;
import '../kabar/bantu_kabar.dart';

// Sertifikat untuk pemegang (/sertifikat: buka, kunci survei dan lainnya, salin tautan) dan halaman verifikasi publik
// (/v dan /v/:kode: sah, dicabut, tidak ditemukan, tanpa akun dan tanpa popup).

const String _kode = '7K3M9QX2HC5V';
const String _url = 'https://drive.google.com/file/d/1AbCdEf/view';

ProgramBimbel _program({bool? terbuka}) {
  final k = kasusSah('program').first;
  final data = Map<String, dynamic>.from(k.data)..remove('sertifikat');
  if (terbuka != null) data['sertifikat'] = {'templatNomor': '{n}/KK/2027', 'terbuka': terbuka};
  return ProgramBimbel.dariMap(idProgramContoh, data);
}

Sertifikat _sertifikat({
  String kode = _kode,
  String judul = 'Bimbel Ayo Kuliah 2027',
  String terbit = '2027-05-03',
  bool berkas = true,
  bool dicabut = false,
  DateTime? syarat,
  bool tambahan = false,
}) => Sertifikat(
  kode: kode,
  uid: uidPesertaContoh,
  programId: idProgramContoh,
  judulProgram: judul,
  peran: 'peserta',
  kelas: 'A',
  nama: 'Siti Aminah',
  nomor: '001/KK/2027',
  peranLabel: 'Peserta',
  keterangan: 'Kehadiran 12 pertemuan',
  terbit: terbit,
  status: dicabut ? StatusSertifikat.dicabut : StatusSertifikat.aktif,
  alasanCabut: dicabut ? 'Nama tertulis salah.' : null,
  dicabutPada: dicabut ? DateTime.utc(2027, 5, 6, 2) : null,
  adaBerkas: berkas,
  syaratTerpenuhi: syarat,
  tambahan: tambahan,
  dibuat: DateTime.utc(2027, 5, 3, 3),
);

Kabar _survei({String id = 's1', String judul = 'Survei akhir program', DateTime? sampai, bool popup = false}) => Kabar(
  id: id,
  programId: idProgramContoh,
  judul: judul,
  isi: 'Bantu kami memperbaiki program.',
  jenis: JenisKabar.formulir,
  popup: popup,
  mulai: DateTime.utc(2027, 3, 25),
  sampai: sampai,
  status: StatusKabar.terbit,
  formulir: const FormulirKabar(
    pertanyaan: [PertanyaanKabar(id: 'saran', label: 'Saran', jenis: JenisPertanyaan.teks, maks: 300)],
    syaratSertifikat: true,
  ),
);

const Verifikasi _verifikasiSah = Verifikasi(
  kode: _kode,
  nomor: '001/KK/2027',
  nama: 'Siti Aminah',
  peranLabel: 'Peserta',
  judulProgram: 'Bimbel Ayo Kuliah 2027',
  periode: '1 Februari 2027 sampai 30 April 2027',
  keterangan: 'Kehadiran 12 pertemuan',
  terbit: '2027-05-03',
);

const Verifikasi _verifikasiSurat = Verifikasi(
  kode: _kode,
  nomor: '001.03/SP/GAK/K3/XII/2026',
  nama: 'Pimpinan CV. Budi Luhur',
  peranLabel: 'Surat Permohonan',
  judulProgram: 'Gerakan Ayo Kuliah 2027',
  keterangan: 'Pengantar Proposal Kemitraan Gerakan Ayo Kuliah 2027',
  terbit: '2026-12-14',
  surat: true,
  lampiran: '1 (satu) berkas proposal',
  penandaTangan: 'Gloria Excelcise Muhamad, S.Psi. (Ketua Komunitas Kertas Kosong)',
);

typedef _Hasil = ({GoRouter router, FakeRepoSertifikat sertifikat, FakeFungsiBimbel fungsi, List<String> dibuka, FakeRepoBimbel repo});

Future<_Hasil> _pasang(
  WidgetTester tester, {
  List<Sertifikat> saya = const [],
  ProgramBimbel? program,
  List<Kabar> kabar = const [],
  List<Kabar> umum = const [],
  List<JawabanKabar> jawaban = const [],
  Map<String, Verifikasi> verifikasi = const {},
  String awal = Rute.sertifikat,
  bool masuk = true,
  bool penjaga = false,
  FakeFungsiBimbel? fungsi,
  ValueNotifier<DateTime>? menit,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
}) async {
  aturLayar(tester, lebar, tinggi);
  final repo = FakeRepoBimbel()
    ..isiProgram(idProgramContoh, program ?? _program(terbuka: true))
    ..isiKabarUmum(umum)
    ..isiKabarProgram(idProgramContoh, kabar)
    ..isiJawabanSaya(idProgramContoh, uidPesertaContoh, jawaban)
    ..isiBacaanKabar(uidPesertaContoh, null);
  repo.jamBacaan = () => sekarangKabar;
  addTearDown(repo.tutup);
  final sertifikat = FakeRepoSertifikat(saya: saya)..verifikasi.addAll(verifikasi);
  addTearDown(sertifikat.tutup);
  final f = fungsi ?? FakeFungsiBimbel();
  final dibuka = <String>[];
  final router = GoRouter(
    initialLocation: awal,
    routes: [
      GoRoute(path: Rute.sertifikat, builder: (context, state) => const HalamanSertifikat()),
      GoRoute(
        path: Rute.verifikasi,
        builder: (context, state) => const HalamanVerifikasi(),
        routes: [GoRoute(path: ':kode', builder: (context, state) => HalamanVerifikasi(kode: state.pathParameters['kode']))],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [
        ...overrideBimbel(
          repo: repo,
          fungsi: f,
          uid: masuk ? uidPesertaContoh : null,
          sekarang: sekarangKabar,
          pendaftaranKabar: [pendaftarKabar()],
          sertifikat: sertifikat,
        ),
        penggunaProvider.overrideWith((ref) => Stream<Pengguna?>.value(masuk ? penggunaKabar : null)),
        // Menit berjalan yang bisa dimajukan tes.
        if (menit != null)
          menitKabarProvider.overrideWith((ref) {
            menit.addListener(ref.invalidateSelf);
            ref.onDispose(() => menit.removeListener(ref.invalidateSelf));
            return menit.value;
          }),
        pembukaTautanProvider.overrideWithValue((url) async {
          dibuka.add(url);
          return true;
        }),
        pembukaSitusProvider.overrideWithValue((url) async {
          dibuka.add('situs:$url');
          return true;
        }),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        builder: (context, child) {
          final isi = MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(skala)), child: child!);
          return penjaga ? PenjagaKabar(router: router, child: isi) : isi;
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (router: router, sertifikat: sertifikat, fungsi: f, dibuka: dibuka, repo: repo);
}

Finder _tombol(String teks) => find.ancestor(of: find.text(teks), matching: find.bySubtype<ButtonStyleButton>());
bool _aktif(WidgetTester tester, String teks) => tester.widget<ButtonStyleButton>(_tombol(teks)).onPressed != null;

Future<void> _ketuk(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f.first);
  await tester.pumpAndSettle();
  await tester.tap(f.first);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(siapkanLokal);

  group('/sertifikat', () {
    testWidgets('daftar milik sendiri, terbaru dulu; tanpa sertifikat tampil keadaan kosong', (tester) async {
      await _pasang(
        tester,
        saya: [
          _sertifikat(kode: '0A1B2C3D4E5F', judul: 'Seminar lama', terbit: '2026-11-01'),
          _sertifikat(judul: 'Bimbel baru'),
        ],
      );
      expect(tester.getTopLeft(find.text('Bimbel baru')).dy, lessThan(tester.getTopLeft(find.text('Seminar lama')).dy));
      expect(find.text('001/KK/2027'), findsNWidgets(2));
      expect(find.text('7K3M-9QX2-HC5V'), findsOneWidget);
      expect(find.text('3 Mei 2027'), findsOneWidget);

      await _pasang(tester);
      expect(find.text('Belum ada sertifikat'), findsOneWidget);
    });

    testWidgets('terbuka: Buka sertifikat meminta tautan ke server lalu membukanya di tab baru; Buka lagi membuka ulang', (tester) async {
      final f = FakeFungsiBimbel()..atur(Kontrak.callableKelolaKabar, {'url': _url}, aksi: Kontrak.aksiKelolaKabarSertifikatBuka);
      final h = await _pasang(tester, saya: [_sertifikat()], fungsi: f);
      expect(find.text('Isi survei dulu'), findsNothing);
      await _ketuk(tester, _tombol('Buka sertifikat'));
      expect(f.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSertifikatBuka).single.data['kode'], _kode);
      expect(h.dibuka, [_url]);
      await tester.tap(find.text('Buka lagi'));
      await tester.pumpAndSettle();
      expect(h.dibuka, [_url, _url]);
    });

    testWidgets('survei syarat belum diisi: Isi survei dulu membuka formulirnya; setelah terkirim diminta menekan Buka sertifikat', (tester) async {
      final f = FakeFungsiBimbel()..atur(Kontrak.callableKelolaKabar, {'dikirim': true, 'diperbaruiMs': 1809396000000}, aksi: Kontrak.aksiKelolaKabarJawab);
      final h = await _pasang(tester, saya: [_sertifikat()], kabar: [_survei()], fungsi: f);
      expect(find.textContaining(pesanSertifikatSurvei), findsOneWidget);
      expect(find.text('Buka sertifikat'), findsNothing);
      await _ketuk(tester, _tombol('Isi survei dulu'));
      expect(find.descendant(of: find.byType(AlertDialog), matching: find.text('Survei akhir program')), findsOneWidget);
      await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'Bagus');
      await tester.tap(find.text('Kirim jawaban'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      final jawab = f.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarJawab).single;
      expect(jawab.data['id'], 's1');
      expect(find.textContaining('Sekarang tekan Buka sertifikat'), findsOneWidget);
      expect(h.dibuka, isEmpty);
    });

    testWidgets('survei sudah diisi, atau syarat sudah pernah lolos: tidak terkunci', (tester) async {
      await _pasang(tester, saya: [_sertifikat()], kabar: [_survei()], jawaban: [jawabanKabar('s1')]);
      expect(_aktif(tester, 'Buka sertifikat'), isTrue);
      await _pasang(tester, saya: [_sertifikat(syarat: DateTime.utc(2027, 5, 5))], kabar: [_survei()]);
      expect(_aktif(tester, 'Buka sertifikat'), isTrue);
      expect(find.text('Isi survei dulu'), findsNothing);
    });

    testWidgets('sertifikat tambahan (A-156) tidak dikunci survei program', (tester) async {
      await _pasang(tester, saya: [_sertifikat(tambahan: true)], kabar: [_survei()]);
      expect(find.text('Isi survei dulu'), findsNothing);
      expect(find.textContaining(pesanSertifikatSurvei), findsNothing);
      expect(_aktif(tester, 'Buka sertifikat'), isTrue);
    });

    group('survei syarat yang sudah lewat waktu selesai (A-203)', () {
      final kemarin = DateTime.utc(2027, 3, 25, 12);
      String tertutup(String judul) =>
          'Survei $judul sudah ditutup sebelum kamu mengisinya, jadi sertifikat ini belum bisa dibuka. Hubungi panitia supaya surveinya dibuka lagi.';

      testWidgets('kartunya menyebut surveinya dan panitia, tanpa tombol; tombolnya kembali bila waktunya diperpanjang', (tester) async {
        final h = await _pasang(tester, saya: [_sertifikat()], kabar: [_survei(sampai: kemarin)]);
        expect(find.text(tertutup('"Survei akhir program"')), findsOneWidget);
        expect(find.text('Isi survei dulu'), findsNothing);
        expect(find.text('Buka sertifikat'), findsNothing);
        expect(find.textContaining(pesanSertifikatSurvei), findsNothing);

        h.repo.isiKabarProgram(idProgramContoh, [_survei(sampai: DateTime.utc(2027, 12, 1))]);
        await tester.pumpAndSettle();
        expect(_aktif(tester, 'Isi survei dulu'), isTrue);
        expect(find.textContaining('sudah ditutup'), findsNothing);
      });

      testWidgets('satu masih dibuka, dua sudah ditutup: yang dibuka tetap bisa diisi, dan sesudahnya tidak disuruh membuka sertifikat', (tester) async {
        final f = FakeFungsiBimbel()..atur(Kontrak.callableKelolaKabar, {'dikirim': true, 'diperbaruiMs': 1809396000000}, aksi: Kontrak.aksiKelolaKabarJawab);
        await _pasang(
          tester,
          saya: [_sertifikat()],
          kabar: [
            _survei(),
            _survei(id: 's2', judul: 'Survei tentor', sampai: kemarin),
            _survei(id: 's3', judul: 'Survei fasilitas', sampai: kemarin),
          ],
          fungsi: f,
        );
        expect(find.textContaining('"Survei tentor"'), findsOneWidget);
        expect(find.textContaining('"Survei fasilitas"'), findsOneWidget);
        await _ketuk(tester, _tombol('Isi survei dulu'));
        await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'Bagus');
        await tester.tap(find.text('Kirim jawaban'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('Terima kasih sudah mengisi survei.'), findsOneWidget);
        expect(find.textContaining('Sekarang tekan'), findsNothing);
      });

      testWidgets('waktu selesainya lewat selagi halaman terbuka: kartunya berubah sendiri', (tester) async {
        final menit = ValueNotifier(sekarangKabar);
        addTearDown(menit.dispose);
        await _pasang(tester, saya: [_sertifikat()], kabar: [_survei(sampai: sekarangKabar.add(const Duration(minutes: 5)))], menit: menit);
        expect(find.text('Isi survei dulu'), findsOneWidget);
        menit.value = sekarangKabar.add(const Duration(minutes: 5));
        await tester.pumpAndSettle();
        expect(find.text('Isi survei dulu'), findsNothing);
        expect(find.text(tertutup('"Survei akhir program"')), findsOneWidget);
      });
    });

    testWidgets('kunci lain: sakelar program mati atau belum diatur, berkas belum ada, dan sertifikat dicabut', (tester) async {
      await _pasang(tester, saya: [_sertifikat()], program: _program(terbuka: false));
      expect(find.text(pesanSertifikatBelumTerbuka), findsOneWidget);
      expect(_aktif(tester, 'Buka sertifikat'), isFalse);

      await _pasang(tester, saya: [_sertifikat()], program: _program());
      expect(find.text(pesanSertifikatBelumTerbuka), findsOneWidget);

      await _pasang(tester, saya: [_sertifikat(berkas: false)]);
      expect(find.text(pesanSertifikatBelumAdaBerkas), findsOneWidget);
      expect(_aktif(tester, 'Buka sertifikat'), isFalse);

      await _pasang(tester, saya: [_sertifikat(dicabut: true)]);
      expect(find.textContaining(pesanSertifikatDicabut), findsOneWidget);
      expect(find.textContaining('Alasan: Nama tertulis salah.'), findsOneWidget);
      expect(find.text('Dicabut'), findsOneWidget);
      expect(find.text('Buka sertifikat'), findsNothing);
      expect(find.text('Salin tautan verifikasi'), findsNothing);
    });

    testWidgets('server menolak membuka: pesannya ditampilkan dan tidak ada tab yang dibuka', (tester) async {
      final f = FakeFungsiBimbel()
        ..aturGalat(
          Kontrak.callableKelolaKabar,
          const GalatBimbel(
            kode: 'failed-precondition',
            pesan: pesanSertifikatSurvei,
            rincian: {
              'alasan': Kontrak.alasanSertifikatSurvei,
              'kabar': ['s9'],
            },
          ),
          aksi: Kontrak.aksiKelolaKabarSertifikatBuka,
        );
      final h = await _pasang(tester, saya: [_sertifikat()], fungsi: f);
      await _ketuk(tester, _tombol('Buka sertifikat'));
      expect(find.text(pesanSertifikatSurvei), findsOneWidget);
      expect(h.dibuka, isEmpty);

      final g = FakeFungsiBimbel()
        ..aturGalat(
          Kontrak.callableKelolaKabar,
          const GalatBimbel(kode: 'failed-precondition', pesan: pesanSertifikatBelumTerbuka),
          aksi: Kontrak.aksiKelolaKabarSertifikatBuka,
        );
      final h2 = await _pasang(tester, saya: [_sertifikat()], fungsi: g);
      await _ketuk(tester, _tombol('Buka sertifikat'));
      expect(find.text(pesanSertifikatBelumTerbuka), findsOneWidget);
      expect(h2.dibuka, isEmpty);
    });

    testWidgets('tautan bukan https dari server tidak dibuka', (tester) async {
      final f = FakeFungsiBimbel()..atur(Kontrak.callableKelolaKabar, {'url': 'javascript:alert(1)'}, aksi: Kontrak.aksiKelolaKabarSertifikatBuka);
      final h = await _pasang(tester, saya: [_sertifikat()], fungsi: f);
      await _ketuk(tester, _tombol('Buka sertifikat'));
      expect(h.dibuka, isEmpty);
      expect(find.text(pesanSertifikatBelumAdaBerkas), findsOneWidget);
    });

    testWidgets('Salin tautan verifikasi menyalin URL publik; Lihat halaman verifikasi membuka /v/kode', (tester) async {
      final disalin = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') disalin.add((call.arguments as Map)['text'] as String);
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      final h = await _pasang(tester, saya: [_sertifikat()], verifikasi: {_kode: _verifikasiSah});
      await _ketuk(tester, _tombol('Salin tautan verifikasi'));
      expect(disalin, ['https://kertas-kosong-portal.web.app/v/7K3M-9QX2-HC5V']);
      await _ketuk(tester, _tombol('Lihat halaman verifikasi'));
      expect(h.router.state.uri.path, '/v/7K3M-9QX2-HC5V');
      expect(find.text('Sertifikat sah'), findsOneWidget);
    });

    for (final (lebar, tinggi, skala) in [(360.0, 640.0, 2.0), (390.0, 844.0, 1.0), (1280.0, 800.0, 1.0)]) {
      testWidgets('tanpa luapan ${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
        await _pasang(
          tester,
          saya: [_sertifikat(judul: 'Bimbel Ayo Kuliah Angkatan 2027 Gelombang Kedua untuk Siswa Kelas Dua Belas'), _sertifikat(kode: '0A1B2C3D4E5F', dicabut: true)],
          kabar: [_survei()],
          lebar: lebar,
          tinggi: tinggi,
          skala: skala,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Isi survei dulu'), findsOneWidget);
      });
    }
  });

  group('/v verifikasi publik', () {
    testWidgets('kolom Kode dokumen dibacakan dengan namanya saja', (tester) async {
      final semantik = tester.ensureSemantics();
      await _pasang(tester, awal: Rute.verifikasi, masuk: false);
      expect(namaKolomTerbaca(tester, find.byType(TextField)), 'Kode dokumen');
      semantik.dispose();
    });

    testWidgets('merek di atas membuka situs komunitas, bukan beranda portal', (tester) async {
      final h = await _pasang(tester, awal: '/v/$_kode', masuk: false, verifikasi: {_kode: _verifikasiSah});
      expect(find.byTooltip('Buka situs Kertas Kosong'), findsOneWidget);
      await _ketuk(tester, find.byType(MerekTautan));
      expect(h.dibuka, ['situs:${Konfigurasi.urlWebsite}']);
      expect(h.router.state.uri.path, '/v/$_kode');
    });

    testWidgets('tombol Ke halaman utama membuka kertaskosong.id di tab yang sama, juga di /v', (tester) async {
      final h = await _pasang(tester, awal: '/v/$_kode', masuk: false, verifikasi: {_kode: _verifikasiSah});
      await _ketuk(tester, _tombol('Ke halaman utama kertaskosong.id'));
      expect(h.dibuka, ['situs:${Konfigurasi.urlWebsite}']);
      expect(Konfigurasi.urlWebsite, 'https://kertaskosong.id');
      final h2 = await _pasang(tester, awal: Rute.verifikasi, masuk: false);
      await _ketuk(tester, _tombol('Ke halaman utama kertaskosong.id'));
      expect(h2.dibuka, ['situs:${Konfigurasi.urlWebsite}']);
    });

    testWidgets('surat resmi: Surat sah dengan rincian surat, tanpa label sertifikat', (tester) async {
      await _pasang(tester, awal: '/v/$_kode', masuk: false, verifikasi: {_kode: _verifikasiSurat});
      expect(find.text('Surat sah'), findsOneWidget);
      expect(find.text('Sertifikat sah'), findsNothing);
      for (final t in [
        'Nomor surat', '001.03/SP/GAK/K3/XII/2026', 'Tanggal surat', '14 Desember 2026', 'Jenis surat', 'Surat Permohonan', 'Hal',
        'Pengantar Proposal Kemitraan Gerakan Ayo Kuliah 2027', 'Ditujukan kepada', 'Pimpinan CV. Budi Luhur', 'Lampiran',
        '1 (satu) berkas proposal', 'Penanda tangan', 'Gloria Excelcise Muhamad, S.Psi. (Ketua Komunitas Kertas Kosong)', 'Kegiatan',
        'Gerakan Ayo Kuliah 2027', '7K3M-9QX2-HC5V',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      for (final t in ['Peran', 'Program', 'Periode']) {
        expect(find.text(t), findsNothing, reason: t);
      }
    });

    testWidgets('surat dicabut: Surat dicabut dan tanggalnya', (tester) async {
      final dicabut = Verifikasi(
        kode: _kode,
        nomor: _verifikasiSurat.nomor,
        nama: _verifikasiSurat.nama,
        terbit: _verifikasiSurat.terbit,
        surat: true,
        penandaTangan: _verifikasiSurat.penandaTangan,
        status: StatusSertifikat.dicabut,
        dicabutPada: DateTime.utc(2027, 1, 6, 2),
      );
      await _pasang(tester, awal: '/v/$_kode', masuk: false, verifikasi: {_kode: dicabut});
      expect(find.text('Surat dicabut'), findsOneWidget);
      expect(find.text('6 Januari 2027'), findsOneWidget);
      expect(find.text('Surat sah'), findsNothing);
    });

    testWidgets('sah, tanpa akun: semua data publik tampil, tanpa menu akun; kode berstrip huruf kecil dinormalkan', (tester) async {
      final h = await _pasang(tester, awal: '/v/7k3m-9qx2-hc5v', masuk: false, verifikasi: {_kode: _verifikasiSah});
      expect(find.text('Sertifikat sah'), findsOneWidget);
      for (final t in ['001/KK/2027', 'Siti Aminah', 'Peserta', 'Bimbel Ayo Kuliah 2027', '1 Februari 2027 sampai 30 April 2027', 'Kehadiran 12 pertemuan', '3 Mei 2027', '7K3M-9QX2-HC5V']) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(find.byType(MenuAkun), findsNothing);
      expect(h.sertifikat.verifikasiDibaca, [_kode]);
    });

    testWidgets('pembaca layar: tiap baris satu simpul berisi label dan isinya, bukan kolom isian kosong', (tester) async {
      await _pasang(tester, awal: '/v/$_kode', masuk: false, verifikasi: {_kode: _verifikasiSah}, tinggi: 1600);
      final terbaca = [
        for (final n in find.semantics.byPredicate((n) => !n.isMergedIntoParent).evaluate())
          if (n.getSemanticsData() case final d when !d.flagsCollection.isTextField) d.label,
      ];
      expect(
        terbaca,
        containsAll([
          'Nomor\n001/KK/2027',
          'Nama\nSiti Aminah',
          'Peran\nPeserta',
          'Program\nBimbel Ayo Kuliah 2027',
          'Periode\n1 Februari 2027 sampai 30 April 2027',
          'Keterangan\nKehadiran 12 pertemuan',
          'Tanggal terbit\n3 Mei 2027',
          'Kode\n7K3M-9QX2-HC5V',
        ]),
      );
    });

    testWidgets('dicabut: status dan tanggal dicabut, tanpa alasan', (tester) async {
      const dicabut = Verifikasi(kode: _kode, nomor: '001/KK/2027', nama: 'Siti Aminah', terbit: '2027-05-03', status: StatusSertifikat.dicabut);
      await _pasang(tester, awal: '/v/$_kode', masuk: false, verifikasi: {_kode: dicabut.salinDicabut(DateTime.utc(2027, 5, 6, 2))});
      expect(find.text('Sertifikat dicabut'), findsOneWidget);
      expect(find.text('Dicabut pada'), findsOneWidget);
      expect(find.text('6 Mei 2027'), findsOneWidget);
      expect(find.text('Sertifikat sah'), findsNothing);
    });

    testWidgets('tidak ditemukan: pesan dan kolom kode untuk mencoba lagi', (tester) async {
      await _pasang(tester, awal: '/v/0A1B-2C3D-4E5F', masuk: false);
      expect(find.text('Dokumen tidak ditemukan'), findsOneWidget);
      expect(find.text('Periksa'), findsOneWidget);
    });

    testWidgets('/v meminta kode: kode salah ditolak di tempat, kode benar (O dan I dinormalkan) membuka hasilnya', (tester) async {
      final h = await _pasang(tester, awal: Rute.verifikasi, masuk: false, verifikasi: {'0A1B2C3D4E5F': _verifikasiSah});
      await tester.enterText(find.byType(TextField), 'ABC');
      await _ketuk(tester, _tombol('Periksa'));
      expect(find.textContaining('Kode terdiri dari 12'), findsOneWidget);
      expect(h.sertifikat.verifikasiDibaca, isEmpty);
      await tester.enterText(find.byType(TextField), 'oa1b 2c3d 4e5f');
      await _ketuk(tester, _tombol('Periksa'));
      expect(h.router.state.uri.path, '/v/0A1B-2C3D-4E5F');
      expect(find.text('Sertifikat sah'), findsOneWidget);
    });

    testWidgets('kode di alamat tidak sah: tidak membaca apa pun', (tester) async {
      final h = await _pasang(tester, awal: '/v/abc', masuk: false);
      expect(find.textContaining('Kode terdiri dari 12'), findsOneWidget);
      expect(h.sertifikat.verifikasiDibaca, isEmpty);
    });

    testWidgets('galat jaringan: pesan dan Coba lagi', (tester) async {
      final sertifikat = FakeRepoSertifikat();
      final h = await _pasangDengan(tester, sertifikat..galatVerifikasi = const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      sertifikat
        ..galatVerifikasi = null
        ..verifikasi[_kode] = _verifikasiSah;
      await _ketuk(tester, find.text('Coba lagi'));
      expect(find.text('Sertifikat sah'), findsOneWidget);
      expect(h, hasLength(2));
    });

    testWidgets('popup kabar tidak pernah tampil di /v, walau akun masuk dan ada popup', (tester) async {
      final h = await _pasang(tester, awal: '/v/$_kode', penjaga: true, umum: [infoKabar('i1')], verifikasi: {_kode: _verifikasiSah});
      expect(find.byType(AlertDialog), findsNothing);
      h.router.go(Rute.sertifikat);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget, reason: 'penjaga memang aktif di halaman anggota');
    });

    for (final (lebar, tinggi, skala) in [(360.0, 640.0, 2.0), (1280.0, 800.0, 1.0)]) {
      testWidgets('tanpa luapan ${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
        await _pasang(tester, awal: '/v/$_kode', masuk: false, verifikasi: {_kode: _verifikasiSah}, lebar: lebar, tinggi: tinggi, skala: skala);
        expect(tester.takeException(), isNull);
        await _pasang(tester, awal: '/v/$_kode', masuk: false, verifikasi: {_kode: _verifikasiSurat}, lebar: lebar, tinggi: tinggi, skala: skala);
        expect(tester.takeException(), isNull);
        await _pasang(tester, awal: Rute.verifikasi, masuk: false, lebar: lebar, tinggi: tinggi, skala: skala);
        expect(tester.takeException(), isNull);
      });
    }
  });
}

/// Pasang halaman verifikasi `/v/<_kode>` tanpa akun dengan repo sertifikat [sertifikat]; mengembalikan kode yang dibaca.
Future<List<String>> _pasangDengan(WidgetTester tester, FakeRepoSertifikat sertifikat) async {
  aturLayar(tester, 390, 844);
  addTearDown(sertifikat.tutup);
  final router = GoRouter(
    initialLocation: '/v/$_kode',
    routes: [GoRoute(path: '/v/:kode', builder: (context, state) => HalamanVerifikasi(kode: state.pathParameters['kode']))],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: overrideBimbel(uid: null, sertifikat: sertifikat),
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return sertifikat.verifikasiDibaca;
}

extension on Verifikasi {
  Verifikasi salinDicabut(DateTime pada) => Verifikasi(
    kode: kode,
    nomor: nomor,
    nama: nama,
    peranLabel: peranLabel,
    judulProgram: judulProgram,
    periode: periode,
    keterangan: keterangan,
    terbit: terbit,
    status: StatusSertifikat.dicabut,
    dicabutPada: pada,
  );
}
