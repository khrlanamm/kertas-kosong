import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/layanan/batas_tulis.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/bimbel/tulis_materi.dart';

import '../bantu/fixture_bimbel.dart';
import 'bantu_tentor.dart';
import 'bantu_unggah_materi.dart';

// Penulis materi: kunci dokumen harus persis yang diizinkan firestore.rules, jalur dan metadata Storage harus lolos
// storage.rules, dan logika nomor, balapan, serta pembersihan harus benar.

const String _pid = idProgramContoh;
const String _pertemuan = 'A_pk_1';
const String _uid = uidTentorContoh;

Set<String> _daftarDi(String teks) => {for (final m in RegExp(r"'([A-Za-z]+)'").allMatches(teks)) m.group(1)!};

String _berkas(String relatif) => File(relatif).readAsStringSync();

Future<GalatBimbel> _galat(Future<Object?> Function() f) async {
  try {
    await f();
  } on GalatBimbel catch (e) {
    return e;
  }
  fail('Seharusnya melempar GalatBimbel.');
}

void main() {
  late PenyimpanPalsu simpan;
  late TulisMateriNyata tulis;

  setUp(() {
    simpan = PenyimpanPalsu();
    tulis = TulisMateriNyata(simpan);
  });

  Future<String> tautan({Iterable<int> terpakai = const [], String judul = 'Modul', String url = 'https://contoh.id/modul'}) =>
      tulis.tambahTautan(programId: _pid, pertemuanId: _pertemuan, uid: _uid, terpakai: terpakai, judul: judul, url: url);

  Future<String> catatan({Iterable<int> terpakai = const [], String judul = 'Ringkasan', String teks = 'Isi **catatan**.'}) =>
      tulis.tambahCatatan(programId: _pid, pertemuanId: _pertemuan, uid: _uid, terpakai: terpakai, judul: judul, teks: teks);

  Future<String> berkas({Iterable<int> terpakai = const [], String nama = 'modul.pdf', Uint8List? data, TokenBatal? batal, void Function(double)? kemajuan}) =>
      tulis.tambahBerkas(
        programId: _pid,
        pertemuanId: _pertemuan,
        uid: _uid,
        terpakai: terpakai,
        judul: 'Modul',
        namaBerkas: nama,
        data: data ?? Uint8List.fromList(List.filled(1024, 7)),
        batal: batal,
        kemajuan: kemajuan,
      );

  group('kunci dokumen sama dengan firestore.rules dan fixture TypeScript', () {
    final rules = _berkas('../../firestore.rules');
    final blokMateri = rules.substring(rules.indexOf('function materiValid'));
    final hanya = _daftarDi(RegExp(r'hasOnly\(\[([^\]]*)\]', dotAll: true).firstMatch(blokMateri)!.group(1)!);
    final wajib = _daftarDi(RegExp(r'hasAll\(\[([^\]]*)\]', dotAll: true).firstMatch(blokMateri)!.group(1)!);
    final blokMatch = rules.substring(rules.indexOf('match /materi/{materiId}'));
    final bolehUbah = _daftarDi(RegExp(r'affectedKeys\(\)\s*\.hasOnly\(\[([^\]]*)\]', dotAll: true).firstMatch(blokMatch)!.group(1)!);

    Set<String> kunciMjs(String nama) {
      final teks = _berkas('../../functions/test/bantu-bimbel.mjs');
      final mulai = teks.indexOf('export const $nama = ');
      expect(mulai, greaterThanOrEqualTo(0), reason: nama);
      final badan = teks.substring(mulai, teks.indexOf('\n});', mulai));
      return {for (final m in RegExp(r'^  ([A-Za-z]+)[,:]', multiLine: true).allMatches(badan)) m.group(1)!};
    }

    test('daftar rules terbaca benar (jaga-jaga pemindai)', () {
      expect(hanya, containsAll(['pertemuanId', 'jenis', 'judul', 'url', 'path', 'nama', 'tipe', 'ukuran', 'teks', 'penulisUid', 'dibuat', 'diperbarui']));
      expect(hanya, hasLength(12));
      expect(wajib, {'pertemuanId', 'jenis', 'judul', 'penulisUid', 'dibuat', 'diperbarui'});
      expect(bolehUbah, {'jenis', 'judul', 'url', 'path', 'nama', 'tipe', 'ukuran', 'teks', 'diperbarui'});
    });

    test('konstanta KunciMateri cocok dengan rules', () {
      expect(KunciMateri.umum, wajib);
      expect(KunciMateri.ubah, bolehUbah);
      for (final k in [KunciMateri.tautan, KunciMateri.berkas, KunciMateri.catatan]) {
        expect(hanya.containsAll(k), isTrue);
        expect(k.containsAll(wajib), isTrue);
      }
    });

    test('dokumen tautan: kunci persis sama dengan materiTautan di bantu-bimbel.mjs', () {
      final d = DokumenMateri.tautan(pertemuanId: _pertemuan, judul: 'J', url: 'https://contoh.id/x', uid: _uid);
      expect(d.keys.toSet(), kunciMjs('materiTautan'));
      expect(d.keys.toSet(), KunciMateri.tautan);
    });

    test('dokumen catatan: kunci persis sama dengan materiCatatan di bantu-bimbel.mjs', () {
      final d = DokumenMateri.catatan(pertemuanId: _pertemuan, judul: 'J', teks: 'T', uid: _uid);
      expect(d.keys.toSet(), kunciMjs('materiCatatan'));
      expect(d.keys.toSet(), KunciMateri.catatan);
    });

    test('dokumen berkas: kunci persis sama dengan materiBerkas di bantu-bimbel.mjs', () {
      final d = DokumenMateri.berkas(pertemuanId: _pertemuan, judul: 'J', path: 'materi/p/A_pk_1/A_pk_1_1.pdf', nama: 'a.pdf', tipe: 'application/pdf', ukuran: 10, uid: _uid);
      expect(d.keys.toSet(), kunciMjs('materiBerkas'));
      expect(d.keys.toSet(), KunciMateri.berkas);
    });

    test('semua dokumen memakai waktu server untuk dibuat dan diperbarui, dan penulisUid = uid', () {
      for (final d in [
        DokumenMateri.tautan(pertemuanId: _pertemuan, judul: 'J', url: 'https://contoh.id/x', uid: _uid),
        DokumenMateri.catatan(pertemuanId: _pertemuan, judul: 'J', teks: 'T', uid: _uid),
        DokumenMateri.berkas(pertemuanId: _pertemuan, judul: 'J', path: 'p', nama: 'a.pdf', tipe: 'application/pdf', ukuran: 1, uid: _uid),
      ]) {
        expect(d['dibuat'], isA<FieldValue>());
        expect(d['diperbarui'], isA<FieldValue>());
        expect(d['penulisUid'], _uid);
      }
    });

    test('pembaruan hanya memuat kolom yang boleh diubah dan waktu server', () {
      for (final jenis in JenisMateri.values) {
        final d = DokumenMateri.ubah(jenis: jenis, judul: 'J', url: 'https://contoh.id/x', teks: 'T');
        expect(bolehUbah.containsAll(d.keys), isTrue, reason: jenis.nilai);
        expect(d['diperbarui'], isA<FieldValue>());
        expect(d.containsKey('penulisUid'), isFalse);
        expect(d.containsKey('dibuat'), isFalse);
        expect(d.containsKey('pertemuanId'), isFalse);
      }
      expect(DokumenMateri.ubah(jenis: JenisMateri.tautan, judul: 'J', url: 'u').keys.toSet(), {'judul', 'url', 'diperbarui'});
      expect(DokumenMateri.ubah(jenis: JenisMateri.catatan, judul: 'J', teks: 't').keys.toSet(), {'judul', 'teks', 'diperbarui'});
      expect(DokumenMateri.ubah(jenis: JenisMateri.berkas, judul: 'J').keys.toSet(), {'judul', 'diperbarui'});
    });
  });

  group('jalur dan metadata Storage', () {
    test('jalur cocok dengan pola rules Firestore dan nama berkas cocok dengan storage.rules', () {
      final path = DokumenMateri.jalurBerkas(_pid, _pertemuan, 'A_pk_1_3', 'pdf');
      expect(path, 'materi/$_pid/A_pk_1/A_pk_1_3.pdf');
      expect(RegExp('^materi/$_pid/A_pk_1/A_pk_1_([1-9]|1[0-9]|20)\\.[a-z0-9]{1,8}\$').hasMatch(path), isTrue);
      expect(RegExp('^A_pk_1_[A-Za-z0-9._-]+\$').hasMatch(path.split('/').last), isTrue);
    });

    test('jenis berkas yang diizinkan sama dengan storage.rules', () {
      final rules = _berkas('../../storage.rules');
      final pola = RegExp(r"contentType\.matches\('\(([^']*)\)'\)").allMatches(rules).map((m) => m.group(1)!).firstWhere((s) => s.contains('application/pdf'));
      final dipakai = RegExp('^($pola)\$'.replaceAll(r'\\.', r'\.'));
      for (final tipe in tipePerEkstensiMateri.values) {
        expect(dipakai.hasMatch(tipe), isTrue, reason: tipe);
      }
      expect(dipakai.hasMatch('text/html'), isFalse);
      expect(dipakai.hasMatch('image/svg+xml'), isFalse);
    });

    test('ekstensi dan tipe', () {
      expect(ekstensiBerkas('Foto.PNG'), 'png');
      expect(tipeBerkasMateri('Foto.PNG'), 'image/png');
      expect(tipeBerkasMateri('a.JPEG'), 'image/jpeg');
      expect(tipeBerkasMateri('a.html'), isNull);
      expect(tipeBerkasMateri('a.svg'), isNull);
      expect(tipeBerkasMateri('a.js'), isNull);
      expect(tipeBerkasMateri('tanpaekstensi'), isNull);
      expect(tipeBerkasMateri('a.'), isNull);
      expect(tipeBerkasMateri('a.panjangsekali'), isNull);
    });

    test('nama berkas dipendekkan dengan ekstensi dipertahankan', () {
      final nama = namaBerkasAman('${'a' * 300}.pdf');
      expect(nama.length, 200);
      expect(nama.endsWith('.pdf'), isTrue);
      expect(namaBerkasAman('  biasa.pdf '), 'biasa.pdf');
    });
  });

  group('nomor id', () {
    test('nomor bebas terkecil 1..20', () {
      expect(TulisMateriNyata.nomorBebas([]), 1);
      expect(TulisMateriNyata.nomorBebas([1, 2, 4]), 3);
      expect(TulisMateriNyata.nomorBebas([2, 3]), 1);
      expect(TulisMateriNyata.nomorBebas([for (var i = 1; i <= 19; i++) i]), 20);
      expect(TulisMateriNyata.nomorBebas([for (var i = 1; i <= 20; i++) i]), isNull);
    });

    test('tambah memakai nomor bebas terkecil', () async {
      expect(await tautan(terpakai: [1, 2, 4]), 'A_pk_1_3');
      expect(simpan.dokumen.keys, ['$_pid/A_pk_1_3']);
    });

    test('pertemuan penuh (20 materi) ditolak dengan pesan jelas tanpa menulis apa pun', () async {
      final semua = [for (var i = 1; i <= 20; i++) i];
      final g = await _galat(() => tautan(terpakai: semua));
      expect(g.kode, 'resource-exhausted');
      expect(g.pesan, contains('20 materi'));
      expect((await _galat(() => catatan(terpakai: semua))).kode, 'resource-exhausted');
      expect((await _galat(() => berkas(terpakai: semua))).kode, 'resource-exhausted');
      expect(simpan.log, isEmpty);
    });
  });

  group('balapan', () {
    test('id yang keburu dipakai: ulangi dengan nomor berikutnya', () async {
      simpan.bentrokId.add('A_pk_1_1');
      final id = await tautan();
      expect(id, 'A_pk_1_2');
      expect(simpan.percobaanBuat, ['A_pk_1_1', 'A_pk_1_2']);
      expect(simpan.dokumen.keys, containsAll(['$_pid/A_pk_1_1', '$_pid/A_pk_1_2']));
      expect(simpan.dokumen['$_pid/A_pk_1_2']!['penulisUid'], _uid);
    });

    test('tiga kali berturut-turut: berhenti dengan pesan, tidak lebih dari tiga percobaan', () async {
      simpan.bentrokId.addAll(['A_pk_1_1', 'A_pk_1_2', 'A_pk_1_3', 'A_pk_1_4']);
      final g = await _galat(() => catatan());
      expect(g.kode, 'aborted');
      expect(g.pesan, contains('bersamaan'));
      expect(simpan.percobaanBuat, ['A_pk_1_1', 'A_pk_1_2', 'A_pk_1_3']);
    });

    test('berkas: balapan membuang berkas yang sudah terunggah lalu mengunggah ulang ke nomor berikutnya', () async {
      simpan.bentrokId.add('A_pk_1_1');
      final id = await berkas();
      expect(id, 'A_pk_1_2');
      expect(simpan.berkas.keys, ['materi/$_pid/A_pk_1/A_pk_1_2.pdf']);
      expect(simpan.log, contains('hapusBerkas:materi/$_pid/A_pk_1/A_pk_1_1.pdf'));
    });

    test('galat yang bukan balapan diteruskan dengan pesan Indonesia, berkas yatim dibersihkan', () async {
      simpan.galatBuat = FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied');
      final g = await _galat(() => berkas());
      expect(g.kode, 'permission-denied');
      expect(g.pesan, 'Kamu tidak punya izin untuk melakukan ini.');
      expect(simpan.berkas, isEmpty);
      expect(simpan.percobaanBuat, hasLength(1));
    });

    test('tulisan yang tertunda bukan balapan: berkasnya tetap ada dan nomor lain tidak dicoba', () async {
      final tertunda = GalatTertunda(Completer<void>().future);
      simpan.galatBuat = tertunda;
      expect(await _galat(() => berkas()), same(tertunda));
      expect(simpan.berkas.keys, ['materi/$_pid/A_pk_1/A_pk_1_1.pdf']);
      expect(simpan.percobaanBuat, ['A_pk_1_1']);
    });
  });

  group('tambah', () {
    test('tautan: dokumen berisi isian yang dirapikan', () async {
      await tautan(judul: '  Modul 1  ', url: ' https://contoh.id/modul ');
      final d = simpan.dokumen['$_pid/A_pk_1_1']!;
      expect(d['judul'], 'Modul 1');
      expect(d['url'], 'https://contoh.id/modul');
      expect(d['jenis'], 'tautan');
      expect(d['pertemuanId'], _pertemuan);
    });

    test('tautan tidak sah ditolak sebelum menulis', () async {
      for (final u in ['http://contoh.id', 'javascript:alert(1)', 'https://localhost', 'https://127.0.0.1/x', 'https://contoh.id:8080/x', 'contoh.id', '']) {
        final g = await _galat(() => tautan(url: u));
        expect(g.kode, 'invalid-argument', reason: u);
      }
      expect(simpan.log, isEmpty);
    });

    test('tautan rapat di tautan atau judul ditolak dengan alasannya (A-222)', () async {
      for (final u in ['https://meet.google.com/abc-defg-hij', 'https://us05web.zoom.us/j/123456789?pwd=abc', 'https://zoom.us/my/nama', 'http://meet.google.com/abc', 'meet.google.com/abc']) {
        expect(
          (await _galat(() => tautan(url: u))).pesan,
          'Tautan rapat (Meet atau Zoom) tidak bisa dijadikan materi. Tautan rapat dibagikan fasilitator.',
          reason: u,
        );
      }
      for (final j in ['Kelas https://meet.google.com/abc-defg-hij', 'zoom.us/j/12345']) {
        const pesan = 'Judul tidak boleh memuat tautan rapat (Meet atau Zoom).';
        expect((await _galat(() => tautan(judul: j))).pesan, pesan, reason: j);
        expect((await _galat(() => catatan(judul: j))).pesan, pesan, reason: j);
      }
      expect(simpan.log, isEmpty);
      // Rekaman Zoom dan situs lain tetap bisa jadi materi, dan kata "Zoom" di judul bukan tautan.
      await tautan(judul: 'Rekaman Zoom fase 1', url: 'https://us02web.zoom.us/rec/share/abc');
      await tautan(url: 'https://drive.google.com/file/d/1abc/view');
    });

    test('judul kosong atau lebih dari 120 karakter ditolak', () async {
      expect((await _galat(() => tautan(judul: '   '))).pesan, 'Judul belum diisi.');
      expect((await _galat(() => tautan(judul: 'x' * 121))).pesan, contains('120'));
      await tautan(judul: 'x' * 120);
    });

    test('catatan: tautan rapat ditolak, batas 5000 karakter', () async {
      for (final t in ['Gabung di https://meet.google.com/abc-defg-hij ya', 'zoom.us/j/12345', 'ZOOM.US/WC/123', 'a\nb https://zoom.us/my/nama']) {
        final g = await _galat(() => catatan(teks: t));
        expect(g.pesan, contains('tautan rapat'), reason: t);
      }
      expect((await _galat(() => catatan(teks: 'a' * 5001))).pesan, contains('5000'));
      expect((await _galat(() => catatan(teks: '   '))).pesan, 'Catatan belum diisi.');
      await catatan(teks: 'a' * 5000);
      expect(simpan.dokumen['$_pid/A_pk_1_1']!['teks'], hasLength(5000));
    });

    test('catatan biasa tersimpan dengan kunci catatan', () async {
      await catatan(teks: 'Rumus: \$x^2\$ dan [tautan](https://contoh.id).');
      final d = simpan.dokumen['$_pid/A_pk_1_1']!;
      expect(d.keys.toSet(), KunciMateri.catatan);
    });

    test('berkas: unggah dengan contentType dan pemilik benar, lalu dokumen dengan jalur yang sama', () async {
      final kemajuan = <double>[];
      final id = await berkas(nama: 'Modul Fisika.PDF', kemajuan: kemajuan.add);
      expect(id, 'A_pk_1_1');
      const path = 'materi/$_pid/A_pk_1/A_pk_1_1.pdf';
      expect(simpan.metaBerkas[path], (tipe: 'application/pdf', uid: _uid));
      final d = simpan.dokumen['$_pid/A_pk_1_1']!;
      expect(d.keys.toSet(), KunciMateri.berkas);
      expect(d['path'], path);
      expect(d['nama'], 'Modul Fisika.PDF');
      expect(d['tipe'], 'application/pdf');
      expect(d['ukuran'], 1024);
      expect(simpan.log.indexWhere((l) => l.startsWith('unggah:')), lessThan(simpan.log.indexWhere((l) => l.startsWith('buat:'))));
      expect(kemajuan.last, 1);
    });

    test('berkas: jenis terlarang, berkas kosong, dan lebih dari 20 MiB ditolak', () async {
      for (final nama in ['a.html', 'a.svg', 'a.js', 'a.exe', 'tanpaekstensi']) {
        expect((await _galat(() => berkas(nama: nama))).pesan, contains('Jenis berkas'), reason: nama);
      }
      expect((await _galat(() => berkas(data: Uint8List(0)))).pesan, 'Berkas kosong.');
      expect((await _galat(() => berkas(data: Uint8List(20 * 1024 * 1024 + 1)))).pesan, contains('20 MB'));
      expect(simpan.log, isEmpty);
      await berkas(data: Uint8List(20 * 1024 * 1024));
    });

    test('berkas: pembatalan menghentikan unggahan tanpa dokumen', () async {
      simpan.tahanUnggah = Completer<void>();
      final token = TokenBatal();
      final proses = _galat(() => berkas(batal: token));
      await Future<void>.delayed(Duration.zero);
      token.batalkan();
      final g = await proses;
      expect(g.kode, 'canceled');
      expect(simpan.dokumen, isEmpty);
      expect(simpan.berkas, isEmpty);
    });

    test('berkas: galat Storage unauthorized dipetakan ke pesan Indonesia', () async {
      simpan.galatUnggah = FirebaseException(plugin: 'firebase_storage', code: 'unauthorized');
      final g = await _galat(() => berkas());
      expect(g.pesan, contains('Kamu tidak boleh mengunggah'));
      expect(simpan.dokumen, isEmpty);
    });
  });

  group('berkas yang sudah ada di Storage (daftar nomor basi, berkas sisa, balapan antar tentor)', () {
    const lain = 'uid-tentor-lain';
    late PenyimpanBerpemilikPemeriksa sim;
    late TulisMateriNyata penulis;

    setUp(() {
      sim = PenyimpanBerpemilikPemeriksa();
      penulis = TulisMateriNyata(sim);
    });

    String jalur(int n, [String ekstensi = 'pdf']) => DokumenMateri.jalurBerkas(_pid, _pertemuan, 'A_pk_1_$n', ekstensi);

    Future<String> tambah(TulisMateriNyata oleh, {Iterable<int> terpakai = const [], TokenBatal? batal}) => oleh.tambahBerkas(
      programId: _pid,
      pertemuanId: _pertemuan,
      uid: _uid,
      terpakai: terpakai,
      judul: 'Modul',
      namaBerkas: 'modul.pdf',
      data: Uint8List.fromList(List.filled(64, 7)),
      batal: batal,
    );

    List<String> unggahan(PenyimpanPalsu s) => s.log.where((l) => l.startsWith('unggah:')).toList();

    test('daftar basi: berkas tab lain milik sendiri sudah ada di nomor itu, tidak ditimpa dan nomor berikutnya dipakai', () async {
      sim.pasangBerkas(jalur(3), uid: _uid, isi: [1, 2, 3]);
      final id = await tambah(penulis, terpakai: [1, 2]); // daftar basi mengira nomor 3 bebas
      expect(id, 'A_pk_1_4');
      expect(sim.berkas[jalur(3)], [1, 2, 3], reason: 'isi berkas lama utuh');
      expect(unggahan(sim), ['unggah:${jalur(4)}'], reason: 'tidak pernah mengunggah ke jalur yang sudah terisi');
      expect(sim.diperiksa, [jalur(3), jalur(4)]);
      expect(sim.dokumen.keys, ['$_pid/A_pk_1_4']);
      expect(sim.dokumen['$_pid/A_pk_1_4']!['path'], jalur(4));
      expect(sim.log.where((l) => l.startsWith('hapusBerkas')), isEmpty);
    });

    test('berkas sisa milik tentor lain (hapus berkas gagal): dilewati, bukan galat "tidak boleh mengunggah"', () async {
      sim.pasangBerkas(jalur(1), uid: lain, isi: [4, 5, 6]);
      final id = await tambah(penulis);
      expect(id, 'A_pk_1_2');
      expect(sim.berkas[jalur(1)], [4, 5, 6]);
      expect(sim.metaBerkas[jalur(1)]!.uid, lain);
      expect(sim.metaBerkas[jalur(2)]!.uid, _uid);
      expect(sim.log.where((l) => l.startsWith('hapusBerkas')), isEmpty, reason: 'berkas orang lain tidak pernah dihapus');
    });

    test('nomor yang dilewati tidak menghabiskan percobaan: empat berkas sisa berturut-turut tetap berhasil', () async {
      for (var n = 1; n <= 4; n++) {
        sim.pasangBerkas(jalur(n), uid: lain);
      }
      expect(TulisMateriNyata.percobaanMaks, lessThan(4));
      final id = await tambah(penulis);
      expect(id, 'A_pk_1_5');
      expect(unggahan(sim), ['unggah:${jalur(5)}']);
      expect(sim.diperiksa, [for (var n = 1; n <= 5; n++) jalur(n)]);
    });

    test('semua nomor terisi berkas sisa: berhenti dengan pesan penuh, tidak berputar dan tidak mengunggah', () async {
      for (var n = 1; n <= 20; n++) {
        sim.pasangBerkas(jalur(n), uid: lain);
      }
      final g = await _galat(() => tambah(penulis));
      expect(g.kode, 'resource-exhausted');
      expect(g.pesan, contains('20 materi'));
      expect(unggahan(sim), isEmpty);
      expect(sim.diperiksa, hasLength(20));
    });

    test('penyimpan tanpa pemeriksa: unggahan ditolak Storage (unauthorized) dianggap balapan, nomor berikutnya dicoba', () async {
      final tanpa = PenyimpanBerpemilik();
      tanpa.pasangBerkas(jalur(1), uid: lain, isi: [4, 5, 6]);
      final id = await tambah(TulisMateriNyata(tanpa));
      expect(id, 'A_pk_1_2');
      expect(unggahan(tanpa), ['unggah:${jalur(1)}', 'unggah:${jalur(2)}']);
      expect(tanpa.berkas[jalur(1)], [4, 5, 6], reason: 'berkas orang lain tidak disentuh');
      expect(tanpa.log.where((l) => l.startsWith('hapusBerkas')), isEmpty);
      expect(tanpa.dokumen.keys, ['$_pid/A_pk_1_2']);
    });

    test('berkas lawan muncul di antara pemeriksaan dan unggahan: ditolak Storage, nomor berikutnya dipakai', () async {
      sim.sebelumUnggah = (path) {
        if (path == jalur(1)) sim.pasangBerkas(path, uid: lain, isi: [7, 7]);
      };
      final id = await tambah(penulis);
      expect(id, 'A_pk_1_2');
      expect(sim.berkas[jalur(1)], [7, 7]);
      expect(sim.metaBerkas[jalur(2)]!.uid, _uid);
    });

    test('ditolak terus (bukan tentor slot ini): sesudah percobaan habis galat izin yang jelas, bukan pesan balapan', () async {
      final ditolak = PenyimpanBerpemilik()..galatUnggah = FirebaseException(plugin: 'firebase_storage', code: 'unauthorized');
      final g = await _galat(() => tambah(TulisMateriNyata(ditolak)));
      expect(g.kode, 'permission-denied');
      expect(g.pesan, contains('Kamu tidak boleh mengunggah'));
      expect(unggahan(ditolak), hasLength(TulisMateriNyata.percobaanMaks));
      expect(ditolak.dokumen, isEmpty);
    });

    test('galat terakhir yang dilaporkan: penolakan izin lalu dua balapan dokumen berakhir sebagai pesan balapan', () async {
      final s = PenyimpanBerpemilik()
        ..pasangBerkas(jalur(1), uid: lain)
        ..bentrokId.addAll(['A_pk_1_2', 'A_pk_1_3']);
      final g = await _galat(() => tambah(TulisMateriNyata(s)));
      expect(g.kode, 'aborted');
      expect(s.percobaanBuat, ['A_pk_1_2', 'A_pk_1_3']);
      expect(s.berkas.containsKey(jalur(1)), isTrue);
    });

    test('balapan dokumen tetap membuang berkas yang baru kita unggah, juga saat pemeriksa dipakai', () async {
      sim.bentrokId.add('A_pk_1_1');
      final id = await tambah(penulis);
      expect(id, 'A_pk_1_2');
      expect(sim.berkas.keys, [jalur(2)]);
      expect(sim.log, contains('hapusBerkas:${jalur(1)}'));
      expect(sim.diperiksa, [jalur(1), jalur(2)]);
    });

    test('dibatalkan selagi pemeriksaan menggantung: langsung berhenti, dan tidak ada yang diunggah (b1-39)', () async {
      final tahan = sim.tahanPeriksa = Completer<void>();
      final token = TokenBatal();
      final hasil = _galat(() => tambah(penulis, batal: token));
      await pumpEventQueue();
      expect(sim.diperiksa, hasLength(1));
      token.batalkan();
      token.batalkan();
      expect((await hasil).kode, 'canceled');
      tahan.completeError(FirebaseException(plugin: 'firebase_storage', code: 'unknown'));
      await pumpEventQueue();
      expect(unggahan(sim), isEmpty);
      expect(sim.dokumen, isEmpty);
    });

    testWidgets('pemeriksaan yang tidak dijawab berhenti sesudah 15 detik dengan pesan koneksi (b1-39)', (tester) async {
      sim.tahanPeriksa = Completer<void>();
      GalatBimbel? galat;
      unawaited(_galat(() => tambah(penulis)).then((g) => galat = g));
      await tester.pump(const Duration(seconds: 14));
      expect(galat, isNull);
      await tester.pump(const Duration(seconds: 1));
      expect(galat?.pesan, GalatBimbel.pesanTakTerjangkau);
      expect(unggahan(sim), isEmpty);
    });

    test('pemeriksaan gagal (jaringan putus): galat Indonesia dan tidak ada yang diunggah', () async {
      sim.galatPeriksa = FirebaseException(plugin: 'firebase_storage', code: 'retry-limit-exceeded');
      final g = await _galat(() => tambah(penulis));
      expect(g.kode, 'unavailable');
      expect(g.pesan, GalatBimbel.pesanTakTerjangkau);
      expect(unggahan(sim), isEmpty);
      expect(sim.dokumen, isEmpty);
    });

    test('jalur kosong: diperiksa sekali lalu diunggah sekali, dengan metadata pemilik', () async {
      final id = await tambah(penulis, terpakai: [1]);
      expect(id, 'A_pk_1_2');
      expect(sim.diperiksa, [jalur(2)]);
      expect(unggahan(sim), ['unggah:${jalur(2)}']);
      expect(sim.metaBerkas[jalur(2)], (tipe: 'application/pdf', uid: _uid));
    });

    test('tautan dan catatan tidak menyentuh Storage', () async {
      await penulis.tambahTautan(programId: _pid, pertemuanId: _pertemuan, uid: _uid, terpakai: const [], judul: 'Modul', url: 'https://contoh.id/modul');
      await penulis.tambahCatatan(programId: _pid, pertemuanId: _pertemuan, uid: _uid, terpakai: const [1], judul: 'Ringkasan', teks: 'Isi catatan.');
      expect(sim.diperiksa, isEmpty);
      expect(unggahan(sim), isEmpty);
      expect(sim.dokumen.keys, ['$_pid/A_pk_1_1', '$_pid/A_pk_1_2']);
    });

    test('berkas sisa dengan ekstensi lain tidak bertabrakan dengan jalur yang akan diunggah', () async {
      sim.pasangBerkas(jalur(1, 'docx'), uid: lain, tipe: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document');
      final id = await tambah(penulis);
      expect(id, 'A_pk_1_1', reason: 'jalurnya berbeda (.docx lawan .pdf), jadi nomor 1 masih bebas');
      expect(sim.berkas.containsKey(jalur(1, 'docx')), isTrue);
    });
  });

  group('ubah dan hapus', () {
    test('ubah tautan mengirim judul, url, dan waktu server saja', () async {
      simpan.pasang(_pid, 'A_pk_1_1', {
        'pertemuanId': _pertemuan,
        'jenis': 'tautan',
        'judul': 'Lama',
        'url': 'https://contoh.id/lama',
        'penulisUid': _uid,
        'dibuat': Timestamp.now(),
        'diperbarui': Timestamp.now(),
      });
      final m = (await simpan.ambil(_pid, 'A_pk_1_1'))!;
      await tulis.ubah(_pid, m, judul: ' Baru ', url: 'https://contoh.id/baru');
      final d = simpan.dokumen['$_pid/A_pk_1_1']!;
      expect(d['judul'], 'Baru');
      expect(d['url'], 'https://contoh.id/baru');
      expect((await _galat(() => tulis.ubah(_pid, m, judul: 'x', url: 'http://contoh.id'))).kode, 'invalid-argument');
    });

    test('ubah catatan menolak tautan rapat; ubah berkas hanya judul', () async {
      final c = materiUji(n: 1, jenis: JenisMateri.catatan);
      expect((await _galat(() => tulis.ubah(_pid, c, judul: 'x', teks: 'zoom.us/j/1'))).pesan, contains('tautan rapat'));
      final b = materiUji(n: 2, jenis: JenisMateri.berkas);
      simpan.pasang(_pid, b.id, {...b.keMap(), 'penulisUid': _uid});
      await tulis.ubah(_pid, b, judul: 'Judul baru');
      expect(simpan.dokumen['$_pid/${b.id}']!['judul'], 'Judul baru');
      expect(simpan.dokumen['$_pid/${b.id}']!['path'], b.path);
    });

    group('hapus materi berkas: berkasnya dulu, lalu dokumennya (r8-31)', () {
      final b = materiUji(n: 1, jenis: JenisMateri.berkas);
      late PenyimpanBerpemilikPemeriksa sim;
      late TulisMateriNyata penulis;

      setUp(() {
        sim = PenyimpanBerpemilikPemeriksa()
          ..pasang(_pid, b.id, {...b.keMap(), 'penulisUid': _uid})
          ..pasangBerkas(b.path, uid: _uid);
        penulis = TulisMateriNyata(sim);
      });

      List<String> dihapus() => sim.log.where((l) => l.startsWith('hapus')).toList();

      test('keduanya terhapus', () async {
        await penulis.hapus(_pid, b);
        expect(dihapus(), ['hapusBerkas:${b.path}', 'hapusDokumen:${b.id}']);
        expect(sim.berkas, isEmpty);
        expect(sim.dokumen, isEmpty);
      });

      test('berkasnya masih ada, atau tidak bisa dipastikan: dokumennya tidak disentuh', () async {
        for (final periksa in [null, FirebaseException(plugin: 'firebase_storage', code: 'retry-limit-exceeded')]) {
          sim
            ..galatHapusBerkas = FirebaseException(plugin: 'firebase_storage', code: 'retry-limit-exceeded')
            ..galatPeriksa = periksa;
          final g = await _galat(() => penulis.hapus(_pid, b));
          expect(g.pesan, 'Penghapusan berkas belum selesai. Periksa koneksi, lalu tekan Hapus lagi.');
          expect(sim.dokumen, hasLength(1));
        }
      });

      testWidgets('penyimpanan tidak menjawab: berhenti sesudah 12 detik, juga bila yang menggantung pemeriksaannya (A10-u01)', (tester) async {
        for (final hapusDijawab in [false, true]) {
          final tahan = Completer<void>();
          sim
            ..tahanHapusBerkas = tahan
            ..tahanPeriksa = Completer<void>();
          GalatBimbel? galat;
          unawaited(_galat(() => penulis.hapus(_pid, b)).then((g) => galat = g));
          await tester.pump(const Duration(seconds: 10));
          if (hapusDijawab) tahan.completeError(FirebaseException(plugin: 'firebase_storage', code: 'retry-limit-exceeded'));
          await tester.pump(const Duration(seconds: 1));
          expect(galat, isNull);
          await tester.pump(const Duration(seconds: 1));
          expect(galat?.pesan, 'Penghapusan berkas belum selesai. Periksa koneksi, lalu tekan Hapus lagi.', reason: 'penghapusan dijawab: $hapusDijawab');
          expect(sim.dokumen, hasLength(1));
        }
        // Batas waktu pemeriksaan yang ditinggalkan.
        await tester.pump(const Duration(seconds: 15));
      });

      // Storage menolak tentor menghapus berkas yang sudah tidak ada dengan `unauthorized`: pemiliknya tidak terbaca lagi.
      test('berkasnya sudah tidak ada: dokumennya tetap terhapus', () async {
        for (final kode in ['unauthorized', 'object-not-found']) {
          sim
            ..berkas.clear()
            ..pasang(_pid, b.id, {...b.keMap(), 'penulisUid': _uid})
            ..galatHapusBerkas = FirebaseException(plugin: 'firebase_storage', code: kode);
          await penulis.hapus(_pid, b);
          expect(sim.dokumen, isEmpty, reason: kode);
        }
      });

      test('dokumennya gagal dihapus sesudah berkasnya terhapus: menghapus lagi menyelesaikannya', () async {
        sim.galatHapusDokumen = FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
        expect((await _galat(() => penulis.hapus(_pid, b))).kode, 'unavailable');
        expect(sim.berkas, isEmpty);
        sim
          ..galatHapusDokumen = null
          ..galatHapusBerkas = FirebaseException(plugin: 'firebase_storage', code: 'unauthorized');
        await penulis.hapus(_pid, b);
        expect(sim.dokumen, isEmpty);
      });
    });

    test('hapus materi tautan tidak menyentuh Storage', () async {
      final m = materiUji(n: 1);
      simpan.pasang(_pid, m.id, {...m.keMap(), 'penulisUid': _uid});
      await tulis.hapus(_pid, m);
      expect(simpan.log.where((l) => l.startsWith('hapusBerkas')), isEmpty);
    });
  });
}
