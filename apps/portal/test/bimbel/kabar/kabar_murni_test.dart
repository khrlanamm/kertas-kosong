import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart' show DocumentSnapshot, Timestamp;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_kabar.dart';
import 'package:portal/data/bimbel/providers_kabar.dart' show konfirmasiKabar;
import 'package:portal/data/model.dart';
import 'package:portal/halaman/bimbel/admin/kabar/susunan_kabar.dart';
import 'package:portal/halaman/kabar/penjaga_kabar.dart' show ruteBolehPopup;
import 'package:portal/layanan/bimbel/hasil_fungsi.dart';
import 'package:portal/util/bimbel/kabar.dart';
import 'package:portal/widget/konten.dart' show Konten;

import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';

// Logika murni kabar: model dari fixture bersama tes TypeScript (functions/test/fixtures/bimbel/kabar.json, jawaban.json,
// bacaan-kabar.json), kesetaraan sasaran dan isian dengan server (functions/test/unit/kabar-murni.test.mjs), hitungan
// lonceng, antrean popup, dan susunan editor admin.

Kabar _fixtureKabar(String nama) {
  final k = kasusSah('kabar').firstWhere((x) => x.nama == nama);
  return Kabar.dariMap(k.id, k.data, programId: idProgramContoh);
}

const _snbp = 'formulir SNBP terbit untuk peserta kelas A dan B, pertanyaan bersyarat dan berkas';
const _libur = 'info draf tanpa sasaran';
const _jadwal = 'kabar otomatis geser jadwal untuk kelas A';

AnggotaKabar _anggota({String peran = 'peserta', String? kelas = 'A', String programId = idProgramContoh, DateTime? sejak, bool? hadirSeminar}) =>
    (programId: programId, peran: peran, kelas: kelas, sejak: sejak, hadirSeminar: hadirSeminar);

final _sekarang = DateTime.utc(2027, 3, 26, 3);

Kabar _info(String id, {DateTime? mulai, bool popup = true, String? programId, DateTime? terbitPada, DateTime? sampai}) => Kabar(
  id: id,
  programId: programId,
  judul: 'Info $id',
  isi: 'Isi $id',
  popup: popup,
  mulai: mulai ?? DateTime.utc(2027, 3, 25),
  sampai: sampai,
  terbitPada: terbitPada,
  status: StatusKabar.terbit,
);

const _formulirSederhana = FormulirKabar(
  pertanyaan: [
    PertanyaanKabar(id: 'status', label: 'Status SNBP', jenis: JenisPertanyaan.pilihan, wajib: true, opsi: [OpsiKabar(id: 'ya', label: 'Ya'), OpsiKabar(id: 'tidak', label: 'Tidak')]),
    PertanyaanKabar(id: 'kampus', label: 'Kampus', jenis: JenisPertanyaan.teks, wajib: true, maks: 50, tampilJika: (id: 'status', nilai: 'ya')),
    PertanyaanKabar(id: 'bukti', label: 'Bukti', jenis: JenisPertanyaan.berkas, tampilJika: (id: 'status', nilai: 'ya')),
    PertanyaanKabar(id: 'saran', label: 'Saran', jenis: JenisPertanyaan.teks, maks: 300),
    PertanyaanKabar(id: 'minat', label: 'Minat', jenis: JenisPertanyaan.pilihan, banyak: true, opsi: [OpsiKabar(id: 'to', label: 'Tryout'), OpsiKabar(id: 'kj', label: 'Konsultasi')]),
  ],
);

Kabar _form(String id, {DateTime? mulai, bool popup = true, int jumlahJawaban = 0, FormulirKabar formulir = _formulirSederhana}) => Kabar(
  id: id,
  programId: idProgramContoh,
  judul: 'Formulir $id',
  jenis: JenisKabar.formulir,
  popup: popup,
  mulai: mulai ?? DateTime.utc(2027, 3, 25),
  status: StatusKabar.terbit,
  formulir: formulir,
  jumlahJawaban: jumlahJawaban,
);

Pendaftar _pendaftar(
  String programId, {
  StatusPendaftar status = StatusPendaftar.diterima,
  String peran = '',
  String? kelas,
  DateTime? dibuat,
  DateTime? diputuskanPada,
  bool seminar = false,
  bool sudahHadir = false,
}) => Pendaftar(
  uid: uidPesertaContoh,
  programId: programId,
  email: 'p@contoh.id',
  status: status,
  kelas: kelas,
  peran: peran,
  dibuat: dibuat,
  diputuskanPada: diputuskanPada,
  seminar: seminar,
  sudahHadir: sudahHadir,
  data: const Pengguna(uid: uidPesertaContoh, nama: 'Siti Aminah', email: 'p@contoh.id', peran: Peran.siswa),
);

// ignore: subtype_of_sealed_class
class _Dok implements DocumentSnapshot<Json> {
  const _Dok(this._isi);

  final Json _isi;

  @override
  String get id => uidPesertaContoh;

  @override
  Json? data() => _isi;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('labelStatusKabar: terbit yang belum mulai adalah Terjadwal', () {
    final sekarang = DateTime.utc(2026, 12, 22, 8);
    expect(labelStatusKabar(StatusKabar.terbit, sekarang.add(const Duration(minutes: 1)), sekarang), 'Terjadwal');
    expect(labelStatusKabar(StatusKabar.terbit, sekarang, sekarang), 'Terbit');
    expect(labelStatusKabar(StatusKabar.terbit, null, sekarang), 'Terbit');
    expect(labelStatusKabar(StatusKabar.draf, sekarang.add(const Duration(days: 1)), sekarang), 'Draf');
  });

  test('labelStatusKabar: terbit yang waktu selesainya sudah tiba adalah Berakhir (A-217)', () {
    final mulai = DateTime.utc(2026, 12, 20);
    final sampai = DateTime.utc(2026, 12, 22, 8);
    String label(DateTime sekarang, {StatusKabar status = StatusKabar.terbit}) => labelStatusKabar(status, mulai, sekarang, sampai: sampai);
    expect(label(sampai.subtract(const Duration(seconds: 1))), 'Terbit');
    expect(label(sampai), 'Berakhir', reason: 'tepat di waktu selesainya popup, lonceng, dan formulirnya berhenti');
    expect(label(sampai.add(const Duration(days: 1))), 'Berakhir');
    expect(label(sampai.add(const Duration(days: 1)), status: StatusKabar.ditarik), 'Ditarik');
    expect(label(sampai.add(const Duration(days: 1)), status: StatusKabar.draf), 'Draf');
    expect(_info('x', mulai: mulai, sampai: sampai).labelStatus(sampai), 'Berakhir');
    expect(_info('x', mulai: mulai).labelStatus(sampai), 'Terbit', reason: 'tanpa waktu selesai');
  });

  group('model dari fixture bersama', () {
    test('kabar formulir SNBP: jenis, sasaran, pertanyaan bersyarat, dan kunci bacaan', () {
      final k = _fixtureKabar(_snbp);
      expect(k.id, 'snbp-2027');
      expect(k.jenis, JenisKabar.formulir);
      expect(k.status, StatusKabar.terbit);
      expect(k.popup, isTrue);
      expect(k.umum, isFalse);
      expect(k.berformulir, isTrue);
      expect(k.dijawab, isTrue);
      expect(k.sasaran.peran, ['peserta']);
      expect(k.sasaran.kelas, ['A', 'B']);
      expect(k.kunciBacaan, '$idProgramContoh/snbp-2027');
      final f = k.formulir!;
      expect(f.syaratSertifikat, isTrue);
      expect(f.pertanyaan.map((p) => p.id), ['status', 'kampus', 'bukti', 'saran', 'minat']);
      expect(f.cari('kampus')!.tampilJika, (id: 'status', nilai: 'ya'));
      expect(f.cari('kampus')!.maksTeks, 200);
      expect(f.cari('minat')!.banyak, isTrue);
      expect(f.cari('bukti')!.jenis, JenisPertanyaan.berkas);
      expect(k.mulai!.isAtSameMomentAs(DateTime.utc(2027, 3, 25, 1)), isTrue);
    });

    test('kabar otomatis jadwal dan info draf', () {
      final j = _fixtureKabar(_jadwal);
      expect(j.otomatis, isTrue);
      expect(j.rujukan, 'A_pu_1');
      expect(j.sasaran.peran, isEmpty);
      expect(j.sasaran.kelas, ['A']);
      final d = _fixtureKabar(_libur);
      expect(d.status, StatusKabar.draf);
      expect(d.formulir, isNull);
      expect(d.sampai, isNull);
    });

    test('bentuk ringkas simpan: bawaan dilewati, maks teks non-bawaan dan syarat tampil dikirim', () {
      final f = _fixtureKabar(_snbp).formulir!;
      final status = f.cari('status')!.keMapSimpan();
      expect(status.containsKey('maks'), isFalse);
      expect(status.containsKey('keterangan'), isFalse);
      expect(status.containsKey('tampilJika'), isFalse);
      expect((status['opsi'] as List).length, 3);
      final kampus = f.cari('kampus')!.keMapSimpan();
      expect(kampus['maks'], 200);
      expect(kampus['tampilJika'], {'id': 'status', 'nilai': 'ya'});
      expect(f.cari('bukti')!.keMapSimpan()['keterangan'], 'PDF atau gambar, paling besar 2 MB.');
      expect(f.cari('minat')!.keMapSimpan()['banyak'], isTrue);
      expect(f.keMapSimpan()['syaratSertifikat'], isTrue);
      // Bentuk ringkas dibaca ulang menjadi pertanyaan yang sama.
      for (final p in f.pertanyaan) {
        expect(PertanyaanKabar.dariMap(p.keMapSimpan()).intiTerkunci, p.intiTerkunci, reason: p.id);
      }
    });

    test('jawaban: pilihan, teks, berkas, dan pilihan ganda', () {
      final k = kasusSah('jawaban').first;
      final j = JawabanKabar.dariMap(k.id, k.data);
      expect(j.uid, uidPesertaContoh);
      expect(j.kabarId, 'snbp-2027');
      expect(j.isian['status']!.pilihan, ['ya']);
      expect(j.isian['kampus']!.teks, 'Universitas Contoh, Teknik Contoh');
      expect(j.isian['bukti']!.berkas!.nama, 'pengumuman-snbp.pdf');
      expect(j.isian['bukti']!.berkas!.ukuran, 184320);
      expect(j.isian['minat']!.pilihan, ['to', 'kj']);
      final kosong = kasusSah('jawaban').firstWhere((x) => x.nama.startsWith('isian kosong'));
      expect(JawabanKabar.dariMap(kosong.id, kosong.data).isian, isEmpty);
    });

    test('bacaan: konfirmasi dan batas 200 butir', () {
      final k = kasusSah('bacaan-kabar').first;
      final b = BacaanKabar.dariMap(k.data);
      expect(b.tertunda, isFalse);
      // Butir fixture ditulis tanpa nomor terbitan (sebelum A-217): berlaku untuk terbitan mana pun.
      expect(b.sudahDikonfirmasi(_fixtureKabar(_snbp)), isTrue);
      expect(b.sudahDikonfirmasi(_info('Pengumuman-1', terbitPada: DateTime.utc(2027, 3, 26))), isTrue);
      expect(b.sudahDikonfirmasi(_info('Pengumuman-2')), isFalse);
      final penuh = BacaanKabar.dariMap(kasusSah('bacaan-kabar').firstWhere((x) => x.nama == 'tepat 200 butir').data);
      expect(penuh.dikonfirmasi, hasLength(200));
      final tambah = rapikanDikonfirmasi([...penuh.dikonfirmasi, '_/baru']);
      expect(tambah, hasLength(Kontrak.batasBacaanDikonfirmasiMaks));
      expect(tambah.first, '_/k1');
      expect(tambah.last, '_/baru');
    });

    test('rapikanDikonfirmasi: kunci rusak dibuang, duplikat menyisakan yang terakhir', () {
      expect(rapikanDikonfirmasi(['_/a', 'p1/b', 'rusak', '_/a', 'p_1/c', 'x/y_z']), ['p1/b', '_/a', 'p_1/c']);
      expect(rapikanDikonfirmasi(['_/a@1806019200', '_/a@', 'p1/b@x', 'p1/b']), ['_/a@1806019200', 'p1/b']);
    });
  });

  group('kabar yang ditarik lalu diterbitkan lagi (A-217)', () {
    final awal = _info('popup', mulai: DateTime.utc(2027, 3, 20), terbitPada: DateTime.utc(2027, 3, 20, 1));
    final ulang = _info('popup', mulai: DateTime.utc(2027, 3, 20), terbitPada: DateTime.utc(2027, 3, 26, 2));
    KeadaanKabar k(Kabar kabar, BacaanKabar bacaan) =>
        susunKeadaanKabar(anggota: const [], kabarUmum: [kabar], kabarProgram: const {}, jawaban: const {}, bacaan: bacaan, sekarang: _sekarang);
    List<String> popup(Kabar kabar, BacaanKabar bacaan, {Set<String> ditunda = const {}}) =>
        [for (final b in k(kabar, bacaan).antreanPopup(ditunda: ditunda)) b.kabar.id];

    test('kunci memuat detik terbitnya; tanpa waktu terbit tetap kunci lama', () {
      expect(awal.kunciTerbit, '_/popup@${DateTime.utc(2027, 3, 20, 1).millisecondsSinceEpoch ~/ 1000}');
      expect(ulang.kunciTerbit, isNot(awal.kunciTerbit));
      expect(_info('popup').kunciTerbit, '_/popup');
      expect(rapikanDikonfirmasi([awal.kunciTerbit]), [awal.kunciTerbit]);
    });

    test('terbitan baru tampil lagi sebagai popup dan dihitung lonceng, sampai dikonfirmasi lagi', () {
      final sudahBaca = BacaanKabar(terakhirDilihat: DateTime.utc(2027, 3, 25), dikonfirmasi: [awal.kunciTerbit]);
      expect(popup(awal, sudahBaca), isEmpty);
      expect(k(awal, sudahBaca).belumDibaca, 0);
      expect(popup(ulang, sudahBaca), ['popup']);
      expect(k(ulang, sudahBaca).belumDibaca, 1);
      final bacaLagi = BacaanKabar(terakhirDilihat: DateTime.utc(2027, 3, 25), dikonfirmasi: [ulang.kunciTerbit]);
      expect(popup(ulang, bacaLagi), isEmpty);
      expect(k(ulang, bacaLagi).belumDibaca, 0);
    });

    test('konfirmasi lama tanpa nomor terbitan berlaku untuk semua terbitan', () {
      final lama = BacaanKabar(terakhirDilihat: DateTime.utc(2027, 3, 25), dikonfirmasi: [awal.kunciBacaan]);
      for (final kabar in [awal, ulang]) {
        expect(popup(kabar, lama), isEmpty);
        expect(k(kabar, lama).belumDibaca, 0);
      }
    });

    test('yang ditunda hanya terbitan yang ditutup: terbitan baru tampil lagi dalam sesi yang sama', () {
      const kosong = BacaanKabar();
      expect(popup(awal, kosong, ditunda: {awal.kunciTerbit}), isEmpty);
      expect(popup(ulang, kosong, ditunda: {awal.kunciTerbit}), ['popup']);
    });

    test('konfirmasi terbitan baru menggantikan yang lama, jadi satu kabar memakai satu butir', () async {
      final repo = FakeRepoBimbel();
      addTearDown(repo.tutup);
      final bacaan = BacaanKabar(terakhirDilihat: DateTime.utc(2027, 3, 25), dikonfirmasi: ['_/lain', awal.kunciTerbit, '_/popup-2@1806019200']);
      await konfirmasiKabar(repo, uidPesertaContoh, bacaan, ulang);
      expect(repo.bacaanDitulis.single.dikonfirmasi, ['_/lain', '_/popup-2@1806019200', ulang.kunciTerbit]);
      expect(repo.bacaanDitulis.single.terakhirDilihat, DateTime.utc(2027, 3, 25));
    });
  });

  group('kabar yang terbit sebelum orangnya diterima (A-217)', () {
    final terbit = DateTime.utc(2027, 3, 20);
    final dilihat = DateTime.utc(2027, 3, 21);
    final diterima = DateTime.utc(2027, 3, 22);
    final kabar = _info('kelas', mulai: terbit, terbitPada: terbit, popup: false, programId: idProgramContoh);
    int baru(DateTime terakhirDilihat, {DateTime? sejak}) => susunKeadaanKabar(
      anggota: [_anggota(sejak: sejak)],
      kabarUmum: const [],
      kabarProgram: {
        idProgramContoh: [kabar],
      },
      jawaban: const {},
      bacaan: BacaanKabar(terakhirDilihat: terakhirDilihat),
      sekarang: _sekarang,
    ).belumDibaca;

    test('dihitung baru sampai halaman Kabar dibuka sesudah diterima', () {
      expect(baru(dilihat, sejak: diterima), 1);
      expect(baru(diterima.add(const Duration(hours: 1)), sejak: diterima), 0);
      expect(baru(dilihat, sejak: DateTime.utc(2027, 3, 1)), 0, reason: 'sudah anggota saat halaman Kabar dibuka');
      expect(baru(dilihat), 0, reason: 'waktu diterimanya tidak diketahui');
    });

    test('kabar umum tidak terpengaruh waktu diterima', () {
      final keadaan = susunKeadaanKabar(
        anggota: [_anggota(sejak: diterima)],
        kabarUmum: [_info('umum', mulai: terbit, terbitPada: terbit, popup: false)],
        kabarProgram: const {},
        jawaban: const {},
        bacaan: BacaanKabar(terakhirDilihat: dilihat),
        sekarang: _sekarang,
      );
      expect(keadaan.belumDibaca, 0);
    });

    test('halaman Kabar yang kosong tidak menulis terakhirDilihat', () {
      KeadaanKabar k(List<Kabar> umum) =>
          susunKeadaanKabar(anggota: const [], kabarUmum: umum, kabarProgram: const {}, jawaban: const {}, bacaan: null, sekarang: _sekarang);
      expect(k(const []).perluDitandai, isFalse);
      expect(k([_info('u')]).perluDitandai, isTrue);
    });
  });

  group('survei sertifikat seminar hanya untuk yang tercatat hadir (A-217)', () {
    final survei = _form('survei', formulir: const FormulirKabar(pertanyaan: [PertanyaanKabar(id: 'p1', label: 'Kesan')], syaratSertifikat: true));
    final biasa = _form('biasa', formulir: const FormulirKabar(pertanyaan: [PertanyaanKabar(id: 'p1', label: 'Kesan')]));

    test('kabarTampil: belum hadir tidak melihat surveinya, tetapi tetap melihat formulir biasa', () {
      expect(kabarTampil(survei, _anggota(kelas: null, hadirSeminar: false), _sekarang), isFalse);
      expect(kabarTampil(survei, _anggota(kelas: null, hadirSeminar: true), _sekarang), isTrue);
      expect(kabarTampil(survei, _anggota(), _sekarang), isTrue, reason: 'bimbel tidak punya catatan hadir seminar');
      expect(kabarTampil(biasa, _anggota(kelas: null, hadirSeminar: false), _sekarang), isTrue);
    });

    test('popup dan lonceng ikut: muncul sendiri begitu hadirnya tercatat', () {
      KeadaanKabar k(bool hadir) => susunKeadaanKabar(
        anggota: [_anggota(kelas: null, hadirSeminar: hadir)],
        kabarUmum: const [],
        kabarProgram: {
          idProgramContoh: [survei],
        },
        jawaban: const {},
        bacaan: null,
        sekarang: _sekarang,
      );
      expect(k(false).belumDibaca, 0);
      expect(k(false).antreanPopup(), isEmpty);
      expect(k(true).belumDibaca, 1);
      expect(k(true).antreanPopup().map((b) => b.kabar.id), ['survei']);
    });
  });

  group('sasaran sama dengan server', () {
    const semua = SasaranKabar();
    final pA = _anggota();
    final pTanpa = _anggota(kelas: null);
    final tentor = _anggota(peran: 'tentor', kelas: null);

    test('sasaranCocok: kosong berarti semua; kelas hanya menyaring peserta; peserta tanpa kelas tidak cocok sasaran berkelas', () {
      expect(sasaranCocok(semua, pA) && sasaranCocok(semua, tentor) && sasaranCocok(semua, pTanpa), isTrue);
      expect(sasaranCocok(const SasaranKabar(peran: ['peserta']), pA), isTrue);
      expect(sasaranCocok(const SasaranKabar(peran: ['peserta']), tentor), isFalse);
      expect(sasaranCocok(const SasaranKabar(kelas: ['A']), pA), isTrue);
      expect(sasaranCocok(const SasaranKabar(kelas: ['B']), pA), isFalse);
      expect(sasaranCocok(const SasaranKabar(kelas: ['A']), pTanpa), isFalse);
      expect(sasaranCocok(const SasaranKabar(kelas: ['B']), tentor), isTrue, reason: 'staf tidak disaring kelas');
      expect(sasaranCocok(const SasaranKabar(peran: ['peserta', 'tentor'], kelas: ['B']), tentor), isTrue);
      expect(sasaranCocok(const SasaranKabar(peran: ['peserta', 'fasilitator'], kelas: ['B']), tentor), isFalse);
    });

    test('sasaranMeluas: kosong selalu meluas; dari kosong ke berisi menyempit; superset meluas', () {
      SasaranKabar s(List<String> peran, List<String> kelas) => SasaranKabar(peran: peran, kelas: kelas);
      expect(sasaranMeluas(s(['peserta'], ['A']), s([], [])), isTrue);
      expect(sasaranMeluas(s(['peserta'], ['A']), s(['peserta', 'tentor'], ['A', 'B'])), isTrue);
      expect(sasaranMeluas(s([], []), s([], [])), isTrue);
      expect(sasaranMeluas(s([], []), s(['peserta'], [])), isFalse);
      expect(sasaranMeluas(s([], []), s([], ['A'])), isFalse);
      expect(sasaranMeluas(s(['peserta', 'tentor'], []), s(['peserta'], [])), isFalse);
      expect(sasaranMeluas(s([], ['A', 'B']), s([], ['A'])), isFalse);
    });

    test('anggotaKabarDari: hanya diterima, peran kosong dibaca peserta, kelas hanya untuk peserta, terbaru dulu, satu per program', () {
      final daftar = [
        _pendaftar('p-lama', kelas: 'A', dibuat: DateTime.utc(2026, 1, 1), diputuskanPada: DateTime.utc(2026, 1, 5)),
        _pendaftar('p-baru', peran: 'tentor', kelas: 'B', dibuat: DateTime.utc(2027, 1, 1)),
        _pendaftar('p-tunggu', status: StatusPendaftar.menunggu, dibuat: DateTime.utc(2027, 2, 1)),
        _pendaftar('p-rusak', peran: 'admin', dibuat: DateTime.utc(2027, 2, 1)),
        _pendaftar('p-lama', peran: 'fasilitator', dibuat: DateTime.utc(2025, 1, 1)),
      ];
      expect(anggotaKabarDari(daftar), [
        (programId: 'p-baru', peran: 'tentor', kelas: null, sejak: DateTime.utc(2027, 1, 1), hadirSeminar: null),
        (programId: 'p-lama', peran: 'peserta', kelas: 'A', sejak: DateTime.utc(2026, 1, 5), hadirSeminar: null),
      ]);
      expect(anggotaKabarDari(daftar, maks: 1), hasLength(1));
    });

    test('Pendaftar.dariDok: waktu diputuskan dan jenis programnya terbaca; dokumen lama tanpa keduanya tetap terbaca (A-217)', () {
      final waktu = DateTime.utc(2027, 1, 5);
      final p = Pendaftar.dariDok(_Dok({'programId': 's1', 'status': 'diterima', 'jenis': 'seminar', 'diputuskanPada': Timestamp.fromDate(waktu)}));
      expect(p.seminar, isTrue);
      expect(p.diputuskanPada!.isAtSameMomentAs(waktu), isTrue);
      final lama = Pendaftar.dariDok(_Dok({'programId': 'p1', 'status': 'diterima'}));
      expect((lama.seminar, lama.diputuskanPada), (false, null));
    });

    test('anggotaKabarDari: seminar membawa catatan hadirnya (A-217)', () {
      final waktu = DateTime.utc(2027, 1, 1);
      expect(anggotaKabarDari([_pendaftar('s1', seminar: true, dibuat: waktu)]).single.hadirSeminar, isFalse);
      expect(anggotaKabarDari([_pendaftar('s1', seminar: true, sudahHadir: true, dibuat: waktu)]).single.hadirSeminar, isTrue);
    });

    test('kabarTampil: terbit, sudah mulai, program dan sasaran cocok', () {
      final snbp = _fixtureKabar(_snbp);
      expect(kabarTampil(snbp, pA, _sekarang), isTrue);
      expect(kabarTampil(snbp, _anggota(kelas: 'C'), _sekarang), isFalse);
      expect(kabarTampil(snbp, tentor, _sekarang), isFalse);
      expect(kabarTampil(snbp, _anggota(programId: 'lain'), _sekarang), isFalse);
      expect(kabarTampil(snbp, pA, DateTime.utc(2027, 3, 24)), isFalse, reason: 'belum mulai');
      expect(kabarTampil(_fixtureKabar(_libur), pA, _sekarang), isFalse, reason: 'draf');
      final jadwal = _fixtureKabar(_jadwal);
      expect(kabarTampil(jadwal, pA, _sekarang), isTrue);
      expect(kabarTampil(jadwal, tentor, _sekarang), isTrue);
      expect(kabarTampil(jadwal, _anggota(kelas: 'B'), _sekarang), isFalse);
      expect(kabarTampil(_info('umum'), null, _sekarang), isTrue);
    });

    test('kabar yang waktu selesainya lewat tetap terbaca di halaman Kabar, tanpa lonceng dan popup', () {
      final habis = _info('habis', sampai: DateTime.utc(2027, 3, 26));
      final keadaan = susunKeadaanKabar(anggota: const [], kabarUmum: [habis], kabarProgram: const {}, jawaban: const {}, bacaan: null, sekarang: _sekarang);
      expect(keadaan.butir.single.kabar.id, 'habis');
      expect(keadaan.belumDibaca, 0);
      expect(keadaan.antreanPopup(), isEmpty);
    });

    test('formulirTerbuka: hanya terbit, berformulir, kabar program, dan di dalam jendela waktu', () {
      final snbp = _fixtureKabar(_snbp);
      expect(formulirTerbuka(snbp, _sekarang), isTrue);
      expect(formulirTerbuka(snbp, DateTime.utc(2027, 4, 30, 17)), isFalse, reason: 'sudah lewat sampai');
      expect(formulirTerbuka(_info('x', programId: idProgramContoh), _sekarang), isFalse);
    });
  });

  group('lonceng dan antrean popup', () {
    final terima = Kabar(
      id: 'penerimaan-peserta',
      programId: idProgramContoh,
      judul: 'Selamat',
      jenis: JenisKabar.formulir,
      popup: true,
      mulai: DateTime.utc(2027, 3, 1),
      status: StatusKabar.terbit,
      sasaran: const SasaranKabar(peran: ['peserta']),
      formulir: const FormulirKabar(labelKonfirmasi: 'Sudah bergabung'),
      sumber: Kontrak.sumberKabarPenerimaan,
    );

    test('pesan penerimaan program yang sudah selesai tidak muncul dan tidak dihitung, tetapi tetap terbaca; kabar lain tidak terpengaruh (A-199)', () {
      for (final bacaan in [null, BacaanKabar(terakhirDilihat: _sekarang)]) {
        KeadaanKabar k(Set<String> selesai) => susunKeadaanKabar(
          anggota: [_anggota()],
          kabarUmum: const [],
          kabarProgram: {
            idProgramContoh: [terima, _form('survei')],
          },
          jawaban: const {},
          bacaan: bacaan,
          sekarang: _sekarang,
          selesai: selesai,
        );
        final selesai = k({idProgramContoh});
        expect(selesai.antreanPopup().map((b) => b.kabar.id), ['survei']);
        expect(selesai.butir.map((b) => b.kabar.id), containsAll(['penerimaan-peserta', 'survei']));
        expect(k({'program-lain'}).antreanPopup().map((b) => b.kabar.id), ['penerimaan-peserta', 'survei']);
        expect(k({'program-lain'}).belumDibaca - selesai.belumDibaca, 1);
      }
    });

    test('pesan penerimaan (A-183): tetap dihitung baru dan tetap popup sampai dijawab, tanpa memicu tulisan terakhirDilihat', () {
      expect(terima.penerimaan, isTrue);
      expect(terima.peranPenerimaan, 'peserta');
      expect(terima.formulir!.konfirmasiSaja, isTrue);
      KeadaanKabar k({List<JawabanKabar> jawaban = const []}) => susunKeadaanKabar(
        anggota: [_anggota()],
        kabarUmum: const [],
        kabarProgram: {
          idProgramContoh: [terima],
        },
        jawaban: {idProgramContoh: jawaban},
        bacaan: BacaanKabar(terakhirDilihat: _sekarang),
        sekarang: _sekarang,
      );
      expect(k().belumDibaca, 1, reason: 'sudah dilihat, tetapi belum dijawab');
      expect(k().perluDitandai, isFalse, reason: 'tidak menulis terakhirDilihat berulang');
      expect(k().antreanPopup().map((b) => b.kabar.id), ['penerimaan-peserta']);
      final dijawab = k(jawaban: [const JawabanKabar(id: 'penerimaan-peserta_uid', uid: uidPesertaContoh, kabarId: 'penerimaan-peserta')]);
      expect(dijawab.belumDibaca, 0);
      expect(dijawab.antreanPopup(), isEmpty);
    });

    test('tanpa dokumen bacaan semua kabar dalam jendela dihitung baru; formulir yang sudah diisi tidak', () {
      final keadaan = susunKeadaanKabar(
        anggota: [_anggota()],
        kabarUmum: [_info('u1'), _info('u2', mulai: DateTime.utc(2027, 4, 1))],
        kabarProgram: {
          idProgramContoh: [_form('f1'), _form('f2')],
        },
        jawaban: {
          idProgramContoh: [const JawabanKabar(id: 'f2_uid', uid: uidPesertaContoh, kabarId: 'f2')],
        },
        bacaan: null,
        sekarang: _sekarang,
      );
      expect(keadaan.butir.map((b) => b.kabar.id), containsAll(['u1', 'f1', 'f2']));
      expect(keadaan.butir.map((b) => b.kabar.id), isNot(contains('u2')), reason: 'belum mulai');
      expect(keadaan.belumDibaca, 2);
      expect(keadaan.perluDitandai, isTrue);
    });

    test('dengan terakhirDilihat: hanya yang terbit atau mulai sesudahnya; konfirmasi mengecualikan; tertunda tidak menghitung', () {
      final lama = _info('lama', mulai: DateTime.utc(2027, 3, 20));
      final baru = _info('baru', mulai: DateTime.utc(2027, 3, 26, 1));
      final terbitUlang = _info('ulang', mulai: DateTime.utc(2027, 3, 20), terbitPada: DateTime.utc(2027, 3, 26, 2));
      KeadaanKabar k(BacaanKabar b) =>
          susunKeadaanKabar(anggota: const [], kabarUmum: [lama, baru, terbitUlang], kabarProgram: const {}, jawaban: const {}, bacaan: b, sekarang: _sekarang);
      final dilihat = BacaanKabar(terakhirDilihat: DateTime.utc(2027, 3, 25));
      expect(k(dilihat).belumDibaca, 2);
      expect(k(BacaanKabar(terakhirDilihat: DateTime.utc(2027, 3, 25), dikonfirmasi: [baru.kunciBacaan])).belumDibaca, 1);
      expect(k(const BacaanKabar()).belumDibaca, 0);
      expect(k(const BacaanKabar()).perluDitandai, isFalse);
      expect(k(BacaanKabar(terakhirDilihat: _sekarang)).perluDitandai, isFalse);
      expect(k(dilihat).perluDitandai, isTrue);
    });

    test('urutan halaman: terbaru dulu menurut waktu terbit atau mulai', () {
      final keadaan = susunKeadaanKabar(
        anggota: const [],
        kabarUmum: [_info('a', mulai: DateTime.utc(2027, 3, 1)), _info('b', mulai: DateTime.utc(2027, 3, 20)), _info('c', mulai: DateTime.utc(2027, 3, 10))],
        kabarProgram: const {},
        jawaban: const {},
        bacaan: null,
        sekarang: _sekarang,
      );
      expect(keadaan.butir.map((b) => b.kabar.id), ['b', 'c', 'a']);
    });

    test('antrean popup: menurut waktu mulai; info dikonfirmasi, formulir diisi, ditunda, dan bukan popup dilewati', () {
      final butir = [
        ButirKabar(kabar: _info('i2', mulai: DateTime.utc(2027, 3, 24))),
        ButirKabar(kabar: _info('i1', mulai: DateTime.utc(2027, 3, 22))),
        ButirKabar(kabar: _info('bukan', popup: false)),
        ButirKabar(kabar: _info('ok', mulai: DateTime.utc(2027, 3, 21))),
        ButirKabar(kabar: _form('f1', mulai: DateTime.utc(2027, 3, 23)), anggota: _anggota()),
        ButirKabar(
          kabar: _form('f2', mulai: DateTime.utc(2027, 3, 20)),
          anggota: _anggota(),
          jawaban: const JawabanKabar(id: 'f2_u', kabarId: 'f2'),
        ),
        ButirKabar(kabar: _info('habis', mulai: DateTime.utc(2027, 3, 1), sampai: DateTime.utc(2027, 3, 2))),
      ];
      final bacaan = BacaanKabar(terakhirDilihat: DateTime.utc(2027, 3, 1), dikonfirmasi: [kunciBacaanKabar(null, 'ok')]);
      expect(antreanPopupKabar(butir, bacaan, _sekarang).map((b) => b.kabar.id), ['i1', 'f1', 'i2']);
      final ditunda = {kunciBacaanKabar(idProgramContoh, 'f1'), kunciBacaanKabar(null, 'i1')};
      expect(antreanPopupKabar(butir, bacaan, _sekarang, ditunda: ditunda).map((b) => b.kabar.id), ['i2']);
    });
  });

  group('isian formulir sama dengan putuskanIsian server, dengan kalimat yang lebih pendek', () {
    const f = _formulirSederhana;

    test('pertanyaan bersyarat tampil hanya bila rujukannya dipilih', () {
      expect(pertanyaanTampil(f, const {}), {'status', 'saran', 'minat'});
      expect(pertanyaanTampil(f, const {'status': ['ya']}), {'status', 'kampus', 'bukti', 'saran', 'minat'});
      expect(pertanyaanTampil(f, const {'status': ['tidak']}), {'status', 'saran', 'minat'});
    });

    test('wajib: pilihan kosong, teks kosong, spasi saja, atau karakter tak terlihat saja ditolak, tanpa mengulang pertanyaannya', () {
      expect(galatIsianKabar(f, teks: const {}, pilihan: const {}), {'status': 'Wajib diisi.'});
      for (final kosong in ['   ', '\u200B\u200B\u200B']) {
        expect(galatIsianKabar(f, teks: {'kampus': kosong}, pilihan: const {'status': ['ya']}), {'kampus': 'Wajib diisi.'});
      }
      expect(galatIsianKabar(f, teks: const {}, pilihan: const {'status': ['tidak']}), isEmpty, reason: 'wajib tersembunyi tidak ditagih');
    });

    test('panjang teks dan satu pilihan', () {
      expect(galatIsianKabar(f, teks: {'kampus': 'x' * 51}, pilihan: const {'status': ['ya']}), {'kampus': 'Maksimal 50 karakter.'});
      expect(galatIsianKabar(f, teks: {'kampus': 'x' * 50}, pilihan: const {'status': ['ya']}), isEmpty);
      expect(galatIsianKabar(f, teks: {'saran': 'y' * 301}, pilihan: const {'status': ['tidak']}), {'saran': 'Maksimal 300 karakter.'});
      expect(galatIsianKabar(f, teks: const {}, pilihan: const {'status': ['ya', 'tidak']})['status'], 'Pertanyaan ini hanya boleh dijawab satu pilihan.');
    });

    test('berkas wajib dihitung dari berkas baru atau tersimpan', () {
      final wajib = FormulirKabar(pertanyaan: [const PertanyaanKabar(id: 'bukti', label: 'Bukti', jenis: JenisPertanyaan.berkas, wajib: true)]);
      expect(galatIsianKabar(wajib, teks: const {}, pilihan: const {}), {'bukti': 'Wajib diisi.'});
      expect(galatIsianKabar(wajib, teks: const {}, pilihan: const {}, berkasAda: {'bukti'}), isEmpty);
    });

    test('isian kirim: hanya pertanyaan tampil, teks dinormalkan, pilihan menurut urutan opsi, pilihan kosong dilewati', () {
      final isi = isianKirimKabar(f, teks: const {'kampus': '  UI  ', 'saran': ''}, pilihan: const {'status': ['ya'], 'minat': ['kj', 'to']});
      expect(isi.teks, {'kampus': 'UI', 'saran': ''});
      expect(isi.pilihan, {'status': ['ya'], 'minat': ['to', 'kj']});
      final tersembunyi = isianKirimKabar(f, teks: const {'kampus': 'UI'}, pilihan: const {'status': ['tidak'], 'minat': []});
      expect(tersembunyi.teks, {'saran': ''});
      expect(tersembunyi.pilihan, {'status': ['tidak']});
    });

    test('tipe berkas dari tanda tangan byte dan nama berkas yang dikirim', () {
      expect(tipeBerkasJawaban(Uint8List.fromList('%PDF-1.7'.codeUnits)), 'application/pdf');
      expect(tipeBerkasJawaban(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0, 0, 0, 0, 0, 0, 0, 0])), 'image/jpeg');
      expect(tipeBerkasJawaban(Uint8List.fromList('halo dunia'.codeUnits)), isNull);
      expect(namaBerkasJawaban('  bukti.pdf  '), 'bukti.pdf');
      expect(namaBerkasJawaban('\u0001'), 'berkas');
      expect(namaBerkasJawaban('a' * 250), hasLength(Kontrak.batasJawabanBerkasNamaMaks));
    });

    test('belumDijawab menghitung pertanyaan yang tampil dan belum terjawab di jawaban tersimpan (A-218)', () {
      const f = FormulirKabar(
        pertanyaan: [
          PertanyaanKabar(id: 'lolos', label: 'Lolos?', jenis: JenisPertanyaan.pilihan, opsi: [OpsiKabar(id: 'ya', label: 'Ya'), OpsiKabar(id: 'tidak', label: 'Tidak')]),
          PertanyaanKabar(id: 'kampus', label: 'Kampus', tampilJika: (id: 'lolos', nilai: 'ya')),
          PertanyaanKabar(id: 'saran', label: 'Saran'),
        ],
      );
      JawabanKabar j(Map<String, IsianKabar> isian) => JawabanKabar(id: 'f_u', isian: isian);
      expect(belumDijawab(f, null), 2, reason: 'kampus belum tampil');
      expect(belumDijawab(f, j(const {})), 2);
      expect(belumDijawab(f, j(const {'lolos': IsianKabar.pilihan(['ya']), 'saran': IsianKabar.teks(' ')})), 2);
      expect(belumDijawab(f, j(const {'lolos': IsianKabar.pilihan(['tidak']), 'saran': IsianKabar.teks('Bagus')})), 0);
      expect(belumDijawab(const FormulirKabar(labelKonfirmasi: 'Siap'), j(const {})), 0);
      expect(jawabanKosong(f, const {'saran': IsianKabar.teks('')}), isTrue);
      expect(jawabanKosong(f, const {'saran': IsianKabar.teks('Bagus')}), isFalse);
      expect(jawabanKosong(const FormulirKabar(labelKonfirmasi: 'Siap'), const {}), isFalse);
    });

    test('nama unduhan berkas memuat pengirimnya, tanpa karakter terlarang, dan ekstensinya utuh (A-218)', () {
      expect(namaUnduhBerkas('Alya Rahmawati', 'kartu pelajar.pdf'), 'Alya Rahmawati - kartu pelajar.pdf');
      expect(namaUnduhBerkas('A/B: "C"', 'bukti\u0001*.jpg'), 'A-B- -C- - bukti--.jpg');
      expect(namaUnduhBerkas('  ', 'bukti.pdf'), 'bukti.pdf');
      final panjang = namaUnduhBerkas('n' * 100, 'bukti.pdf');
      expect(panjang, '${'n' * 60} - bukti.pdf');
    });

    test('sebab berkas ditolak: ukurannya disebut, dan pengganti yang ditolak tidak mengubah berkas sebelumnya (A-218)', () {
      const mb = 1024 * 1024;
      expect(pesanBerkasTerlaluBesar(3 * mb), 'Ukuran berkas ini 3,0 MB, padahal paling besar 2 MB. Perkecil dulu, misalnya dengan mengurangi halamannya.');
      expect(pesanBerkasTerlaluBesar(2 * mb + 1), startsWith('Ukuran berkas ini sedikit di atas 2 MB. Perkecil dulu'));
      expect(catatanBerkasDitolak('Sebabnya.', nama: 'a.pdf'), 'a.pdf tidak dipakai. Sebabnya. Berkas sebelumnya tetap dipakai.');
      expect(catatanBerkasDitolak('Sebabnya.', benda: 'Gambar'), 'Sebabnya. Gambar sebelumnya tetap dipakai.');
    });
  });

  group('editor admin', () {
    test('galatFormulirEditor: kosong, opsi, batas teks, syarat tampil, dan dua unggah berkas', () {
      expect(galatFormulirEditor(const FormulirKabar()), contains('Kabar formulir butuh minimal satu pertanyaan.'));
      expect(galatFormulirEditor(_formulirSederhana), isEmpty);
      final satuOpsi = FormulirKabar(pertanyaan: [const PertanyaanKabar(id: 'p1', label: 'A', jenis: JenisPertanyaan.pilihan, opsi: [OpsiKabar(id: 'o1', label: 'x')])]);
      expect(galatFormulirEditor(satuOpsi).single, contains('butuh 2 sampai 10 opsi'));
      final teksNol = FormulirKabar(pertanyaan: [const PertanyaanKabar(id: 'p1', label: 'A', maks: 0)]);
      expect(galatFormulirEditor(teksNol).single, contains('batas karakter'));
      final maju = FormulirKabar(
        pertanyaan: [
          const PertanyaanKabar(id: 'p1', label: 'A', tampilJika: (id: 'p2', nilai: 'ya')),
          PertanyaanKabar(id: 'p2', label: 'B', jenis: JenisPertanyaan.pilihan, opsi: opsiYaTidak),
        ],
      );
      expect(galatFormulirEditor(maju).single, contains('hanya boleh merujuk pertanyaan pilihan sebelumnya'));
      final tigaBerkas = FormulirKabar(
        pertanyaan: [for (var i = 1; i <= 3; i++) PertanyaanKabar(id: 'b$i', label: 'Berkas $i', jenis: JenisPertanyaan.berkas)],
      );
      expect(galatFormulirEditor(tigaBerkas), contains('Paling banyak 2 pertanyaan unggah berkas per formulir.'));
    });

    test('batas pembangun: 20 pertanyaan dan 2 unggah berkas; id baru tidak bentrok', () {
      final sembilanBelas = [for (var i = 1; i <= 19; i++) PertanyaanKabar(id: 'p$i', label: 'P$i')];
      expect(bisaTambahPertanyaan(sembilanBelas), isTrue);
      expect(bisaTambahPertanyaan([...sembilanBelas, const PertanyaanKabar(id: 'p20')]), isFalse);
      final berkas = [for (var i = 1; i <= 2; i++) PertanyaanKabar(id: 'b$i', jenis: JenisPertanyaan.berkas)];
      expect(bisaTambahBerkas(berkas.take(1).toList()), isTrue);
      expect(bisaTambahBerkas(berkas), isFalse);
      expect(idBaruKabar('p', ['p1', 'p2', 'p4']), 'p3');
      expect(RegExp(Kontrak.polaIdPertanyaan).hasMatch(idBaruKabar('o', const [])), isTrue);
      expect(pertanyaanBaru('p1', JenisPertanyaan.pilihan).opsi, opsiYaTidak);
      expect(pertanyaanBaru('p1', JenisPertanyaan.teks).maksTeks, Kontrak.batasKabarTeksBawaan);
    });

    test('ganti jenis membuang kunci yang tidak berlaku', () {
      final pilihan = PertanyaanKabar(id: 'p1', label: 'A', jenis: JenisPertanyaan.pilihan, banyak: true, opsi: opsiYaTidak);
      final teks = gantiJenisPertanyaan(pilihan, JenisPertanyaan.teks);
      expect(teks.opsi, isEmpty);
      expect(teks.banyak, isFalse);
      expect(teks.maksTeks, Kontrak.batasKabarTeksBawaan);
      final berkas = gantiJenisPertanyaan(teks, JenisPertanyaan.berkas);
      expect(berkas.maks, isNull);
    });

    test('galatSyaratTampil: rujukan harus pertanyaan pilihan sebelumnya yang tidak bersyarat, dan opsinya masih ada (A-217)', () {
      final pilihan = PertanyaanKabar(id: 'p1', label: 'A', jenis: JenisPertanyaan.pilihan, opsi: opsiYaTidak);
      const anak = PertanyaanKabar(id: 'p2', label: 'B', tampilJika: (id: 'p1', nilai: 'ya'));
      const salahRujukan = 'syarat tampil hanya boleh merujuk pertanyaan pilihan sebelumnya yang tidak bersyarat.';
      expect(galatSyaratTampil([pilihan, anak], 0), isNull, reason: 'tanpa syarat');
      expect(galatSyaratTampil([pilihan, anak], 1), isNull);
      expect(galatSyaratTampil([gantiJenisPertanyaan(pilihan, JenisPertanyaan.teks), anak], 1), salahRujukan, reason: 'rujukannya bukan pilihan lagi');
      expect(galatSyaratTampil([anak, pilihan], 0), salahRujukan, reason: 'rujukannya sesudahnya');
      expect(galatSyaratTampil([anak], 0), salahRujukan, reason: 'rujukannya dihapus');
      final bersyarat = PertanyaanKabar(id: 'p3', label: 'C', jenis: JenisPertanyaan.pilihan, opsi: opsiYaTidak, tampilJika: (id: 'p1', nilai: 'ya'));
      expect(galatSyaratTampil([pilihan, bersyarat, anak], 2), isNull);
      expect(galatSyaratTampil([pilihan, bersyarat, anak.salin(tampilJika: (id: 'p3', nilai: 'ya'))], 2), salahRujukan, reason: 'rujukannya bersyarat');
      expect(galatSyaratTampil([pilihan.salin(opsi: opsiSkala5), anak], 1), 'pilih jawaban yang membuat pertanyaan ini tampil.');
      expect(rujukanSyaratTampil([pilihan, anak, pilihan], 2).map((p) => p.id), ['p1']);
    });

    test('periksaFormulirEditor: menyebut id pertanyaan dan bagian yang salah, dengan kalimat yang sama (A-217)', () {
      final f = FormulirKabar(
        pertanyaan: [
          const PertanyaanKabar(id: 'p1', label: '  '),
          PertanyaanKabar(id: 'p2', label: 'B', keterangan: 'x' * 301),
          const PertanyaanKabar(id: 'p3', label: 'C', jenis: JenisPertanyaan.pilihan, opsi: [OpsiKabar(id: 'o1', label: 'x')]),
          const PertanyaanKabar(id: 'p4', label: 'D', maks: 0),
          const PertanyaanKabar(id: 'p5', label: 'E', tampilJika: (id: 'p9', nilai: 'ya')),
        ],
      );
      final hasil = periksaFormulirEditor(f);
      expect([for (final h in hasil) (h.id, h.bagian)], [('p1', 'label'), ('p2', 'keterangan'), ('p3', 'opsi'), ('p4', 'teks'), ('p5', 'syarat')]);
      expect(hasil.first.pesan, 'Pertanyaan 1: tulis pertanyaannya.');
      expect(galatFormulirEditor(f), [for (final h in hasil) h.pesan]);
      final kosong = periksaFormulirEditor(const FormulirKabar()).single;
      expect((kosong.id, kosong.bagian), (null, ''));
      expect(periksaFormulirEditor(_formulirSederhana), isEmpty);
    });

    test('opsiSiapPakai: opsi kosong atau salah satu susunan siap pakai, bukan opsi yang sudah ditulis (A-217)', () {
      for (final siap in [opsiYaTidak, opsiYaMungkinTidak, opsiSkala5]) {
        expect(opsiSiapPakai(siap), isTrue);
      }
      expect(opsiSiapPakai(const []), isTrue);
      expect(opsiSiapPakai(const [OpsiKabar(id: 'o1', label: ''), OpsiKabar(id: 'o2', label: ' ')]), isTrue);
      expect(opsiSiapPakai(const [OpsiKabar(id: 'o1', label: 'Setuju'), OpsiKabar(id: 'o2', label: '')]), isFalse);
      expect(opsiSiapPakai([opsiYaTidak.first, const OpsiKabar(id: 'tidak', label: 'Belum')]), isFalse);
      expect(opsiSiapPakai([...opsiYaTidak, const OpsiKabar(id: 'o3', label: 'Lainnya')]), isFalse);
    });

    test('perubahan terkunci setelah dijawab sama dengan rencanaSimpan server', () {
      final lama = _form('f', jumlahJawaban: 3);
      final mulai = lama.mulai!;
      final f = lama.formulir!;
      expect(galatPerubahanTerkunci(lama, jenis: JenisKabar.formulir, mulai: mulai, formulir: f, sasaran: const SasaranKabar()), isEmpty);
      // Label, keterangan, dan label opsi boleh berubah.
      final ubahLabel = FormulirKabar(pertanyaan: [for (final p in f.pertanyaan) p.salin(label: '${p.label}!', keterangan: 'baru')]);
      expect(galatPerubahanTerkunci(lama, jenis: JenisKabar.formulir, mulai: mulai, formulir: ubahLabel, sasaran: const SasaranKabar()), isEmpty);
      expect(
        galatPerubahanTerkunci(lama, jenis: JenisKabar.formulir, mulai: mulai.add(const Duration(hours: 1)), formulir: f, sasaran: const SasaranKabar()),
        ['Kabar ini sudah dijawab; jenis, waktu mulai, dan syarat sertifikat tidak bisa diubah.'],
      );
      final hapus = FormulirKabar(pertanyaan: f.pertanyaan.skip(1).toList());
      expect(
        galatPerubahanTerkunci(lama, jenis: JenisKabar.formulir, mulai: mulai, formulir: hapus, sasaran: const SasaranKabar()),
        ['Formulir sudah dijawab; pertanyaan tidak bisa dihapus atau diubah jenisnya.'],
      );
      final tambahWajib = FormulirKabar(pertanyaan: [...f.pertanyaan, const PertanyaanKabar(id: 'baru', label: 'Baru', wajib: true)]);
      expect(
        galatPerubahanTerkunci(lama, jenis: JenisKabar.formulir, mulai: mulai, formulir: tambahWajib, sasaran: const SasaranKabar()),
        ['Formulir sudah dijawab; pertanyaan baru tidak boleh wajib.'],
      );
      final tambahOpsional = FormulirKabar(pertanyaan: [...f.pertanyaan, const PertanyaanKabar(id: 'baru', label: 'Baru')]);
      expect(galatPerubahanTerkunci(lama, jenis: JenisKabar.formulir, mulai: mulai, formulir: tambahOpsional, sasaran: const SasaranKabar()), isEmpty);
      expect(
        galatPerubahanTerkunci(lama, jenis: JenisKabar.formulir, mulai: mulai, formulir: f, sasaran: const SasaranKabar(peran: ['peserta'])),
        ['Kabar ini sudah dijawab; sasarannya hanya bisa diperluas.'],
      );
      expect(galatPerubahanTerkunci(_form('baru'), jenis: JenisKabar.info, mulai: mulai, formulir: null, sasaran: const SasaranKabar()), isEmpty);
    });

    test('isiKabarSama: membandingkan isi yang disimpan server, bukan status atau cara menulisnya (A-217)', () {
      final a = Kabar(
        id: 'k',
        programId: idProgramContoh,
        judul: 'Jadwal libur',
        isi: 'Libur 1 Januari.',
        jenis: JenisKabar.formulir,
        popup: true,
        mulai: DateTime.utc(2027, 3, 25, 1),
        sampai: DateTime.utc(2027, 4, 1),
        status: StatusKabar.draf,
        sasaran: const SasaranKabar(peran: ['peserta', 'tentor'], kelas: ['A', 'B']),
        formulir: _formulirSederhana,
        diperbarui: DateTime.utc(2027, 3, 25),
      );
      Kabar ubah({
        String? judul,
        String? isi,
        JenisKabar? jenis,
        bool? popup,
        DateTime? mulai,
        DateTime? sampai,
        bool tanpaSampai = false,
        SasaranKabar? sasaran,
        FormulirKabar? formulir,
        bool tanpaFormulir = false,
      }) => Kabar(
        id: 'k',
        programId: idProgramContoh,
        judul: judul ?? a.judul,
        isi: isi ?? a.isi,
        jenis: jenis ?? a.jenis,
        popup: popup ?? a.popup,
        mulai: mulai ?? a.mulai,
        sampai: tanpaSampai ? null : (sampai ?? a.sampai),
        sasaran: sasaran ?? a.sasaran,
        formulir: tanpaFormulir ? null : (formulir ?? a.formulir),
        // Status, hitungan, dan stempel tidak ikut dibandingkan.
        status: StatusKabar.terbit,
        jumlahJawaban: 9,
        terbitPada: DateTime.utc(2027, 3, 26),
        diperbarui: DateTime.utc(2027, 3, 26),
      );
      final sama = <String, Kabar>{
        'status, hitungan, dan stempel': ubah(),
        'tepi judul': ubah(judul: ' Jadwal libur '),
        'tepi dan akhir baris isi': ubah(isi: 'Libur 1 Januari.\r\n\n'),
        'zona waktu': ubah(mulai: a.mulai!.toLocal(), sampai: a.sampai!.toLocal()),
        'urutan sasaran': ubah(sasaran: const SasaranKabar(peran: ['tentor', 'peserta'], kelas: ['B', 'A'])),
      };
      for (final e in sama.entries) {
        expect(isiKabarSama(a, e.value), isTrue, reason: e.key);
      }
      final beda = <String, Kabar>{
        'judul': ubah(judul: 'Jadwal masuk'),
        'isi': ubah(isi: 'Libur 1 sampai 3 Januari.'),
        'jenis': ubah(jenis: JenisKabar.info),
        'popup': ubah(popup: false),
        'mulai': ubah(mulai: DateTime.utc(2027, 3, 25, 2)),
        'sampai': ubah(sampai: DateTime.utc(2027, 4, 2)),
        'tanpa sampai': ubah(tanpaSampai: true),
        'peran': ubah(sasaran: const SasaranKabar(peran: ['peserta'], kelas: ['A', 'B'])),
        'kelas': ubah(sasaran: const SasaranKabar(peran: ['peserta', 'tentor'])),
        'pertanyaan': ubah(formulir: FormulirKabar(pertanyaan: _formulirSederhana.pertanyaan.take(1).toList())),
        'syarat sertifikat': ubah(formulir: FormulirKabar(pertanyaan: _formulirSederhana.pertanyaan, syaratSertifikat: true)),
        'label tombol': ubah(formulir: FormulirKabar(pertanyaan: _formulirSederhana.pertanyaan, labelKonfirmasi: 'Sudah')),
        'tanpa formulir': ubah(tanpaFormulir: true),
      };
      for (final e in beda.entries) {
        expect(isiKabarSama(a, e.value), isFalse, reason: e.key);
      }
      expect(isiKabarSama(null, null), isTrue);
      expect(isiKabarSama(a, null), isFalse);
      expect(isiKabarSama(null, a), isFalse);
    });

    test('formulir kirim memangkas label; sasaran kelas tanpa peserta ditolak', () {
      final f = formulirKirim([PertanyaanKabar(id: 'p1', label: '  Apa?  ', jenis: JenisPertanyaan.pilihan, opsi: const [OpsiKabar(id: 'o1', label: ' Ya '), OpsiKabar(id: 'o2', label: 'Tidak')])]);
      expect(f.pertanyaan.single.label, 'Apa?');
      expect(f.pertanyaan.single.opsi.first.label, 'Ya');
      expect(f.syaratSertifikat, isFalse);
      expect(galatSasaranKabar(const SasaranKabar(peran: ['tentor'], kelas: ['A'])), 'Filter kelas hanya berlaku untuk peserta.');
      expect(galatSasaranKabar(const SasaranKabar(peran: ['peserta', 'tentor'], kelas: ['A'])), isNull);
      expect(ringkasSasaran(const SasaranKabar()), 'Semua anggota');
      expect(ringkasSasaran(const SasaranKabar(peran: ['peserta'], kelas: ['A', 'B'])), 'Peserta · Kelas A, B');
    });

    test('CSV hasil: kepala per pertanyaan, pilihan menjadi label, berkas menjadi nama dan ukuran', () {
      const h = HasilKabar(
        jumlahJawaban: 1,
        jawaban: [
          JawabanHasilKabar(
            uid: 'u1',
            nama: 'Siti Aminah',
            peran: 'peserta',
            kelas: 'A',
            isian: {
              'status': IsianKabar.pilihan(['ya']),
              'kampus': IsianKabar.teks('UI'),
              'bukti': IsianKabar.berkas(BerkasJawaban(nama: 'b.pdf', tipe: 'application/pdf', ukuran: 2048)),
              'minat': IsianKabar.pilihan(['to', 'kj']),
            },
          ),
        ],
      );
      final baris = barisCsvHasilKabar(_formulirSederhana, h);
      expect(baris.first, ['Nama', 'Status', 'Peran', 'Nomor WhatsApp', 'Kelas', 'Dikirim', 'Diperbarui', 'Status SNBP', 'Kampus', 'Bukti', 'Saran', 'Minat']);
      expect(baris[1].take(5), ['Siti Aminah', 'Sudah', 'Peserta', '', 'A']);
      expect(baris[1].skip(7), ['Ya', 'UI', 'b.pdf (${ukuranBerkasTeks(2048)})', '', 'Tryout; Konsultasi']);
      expect(namaCsvHasilKabar('Formulir SNBP 2027!'), 'hasil-Formulir-SNBP-2027.csv');
    });

    test('CSV hasil: jawaban teks berupa angka panjang ditulis berkelompok; pilihan, berkas, dan tabel di layar tetap (A-212)', () {
      const f = FormulirKabar(
        pertanyaan: [
          PertanyaanKabar(id: 'wa', jenis: JenisPertanyaan.teks, label: 'Nomor WhatsApp orang tua'),
          PertanyaanKabar(id: 'nilai', jenis: JenisPertanyaan.teks, label: 'Nilai'),
          PertanyaanKabar(id: 'catatan', jenis: JenisPertanyaan.teks, label: 'Catatan'),
          PertanyaanKabar(id: 'gelombang', jenis: JenisPertanyaan.pilihan, label: 'Gelombang', opsi: [OpsiKabar(id: 'g1', label: '20270401')]),
        ],
      );
      const isian = {
        'wa': IsianKabar.teks('081234567890'),
        'nilai': IsianKabar.teks('85'),
        'catatan': IsianKabar.teks('08 dan catatan'),
        'gelombang': IsianKabar.pilihan(['g1']),
      };
      const h = HasilKabar(jumlahJawaban: 1, jawaban: [JawabanHasilKabar(uid: 'u1', nama: 'Siti Aminah', isian: isian)]);
      expect(barisCsvHasilKabar(f, h)[1].skip(7), ['0812 3456 7890', '85', '08 dan catatan', '20270401']);
      expect(teksIsianKabar(f.pertanyaan.first, isian['wa']), '081234567890');
    });

    test('peringkat tryout: judul tryoutnya, hanya yang berskor, nama singkat, skor dua desimal berkoma, paling banyak N (A-224)', () {
      final sesi = [
        const Sesi(id: 's1', uid: 'u1', ujianId: 't', nama: 'Siti Aminah', skorRata: 650.5),
        const Sesi(id: 's2', uid: 'u2', ujianId: 't', nama: 'Budi', skorRata: 700),
        const Sesi(id: 's3', uid: 'u3', ujianId: 't', nama: 'Tanpa Skor'),
        const Sesi(id: 's4', uid: 'u4', ujianId: 't', nama: 'Rina Kartika Sari', skorRata: 600),
      ];
      expect(
        peringkatTryoutMarkdown('Tryout Akbar 1', sesi, 2),
        ['Peringkat Tryout Akbar 1', '', '| Peringkat | Nama | Skor |', '| ---: | --- | ---: |', '| 1 | Budi | 700,00 |', '| 2 | Siti A. | 650,50 |'].join('\n'),
      );
      expect(peringkatTryoutMarkdown('Tryout Akbar 1', sesi, 10).split('\n'), hasLength(7));
    });

    test('peringkat tryout: skor dan jumlah benar yang sama berbagi peringkat, dan yang seri di batasnya ikut (A-225)', () {
      final sesi = [
        const Sesi(id: 's1', uid: 'u1', ujianId: 't', nama: 'Ani', skorRata: 700, totalBenar: 50),
        const Sesi(id: 's2', uid: 'u2', ujianId: 't', nama: 'Dimas', skorRata: 650, totalBenar: 40),
        const Sesi(id: 's3', uid: 'u3', ujianId: 't', nama: 'Bagas', skorRata: 650, totalBenar: 40),
        const Sesi(id: 's4', uid: 'u4', ujianId: 't', nama: 'Citra', skorRata: 600, totalBenar: 40),
      ];
      List<String> baris(int jumlah) => peringkatTryoutMarkdown('Tryout', sesi, jumlah).split('\n').skip(4).toList();
      expect(baris(2), ['| 1 | Ani | 700,00 |', '| 2 | Bagas | 650,00 |', '| 2 | Dimas | 650,00 |']);
      expect(baris(4).last, '| 4 | Citra | 600,00 |');
      expect(baris(1), hasLength(1));
    });

    testWidgets('peringkat tryout: nama tampil persis seperti ditulis, bukan tautan, gambar, rumus, atau huruf miring (A-225)', (tester) async {
      final asli = Konten.pembuka;
      final dibuka = <Uri>[];
      Konten.pembuka = (u) async {
        dibuka.add(u);
        return true;
      };
      addTearDown(() => Konten.pembuka = asli);
      for (final nama in const [
        '[Juara](https://contoh.com/klaim)',
        r'![x](https://contoh.com/a.png) $5 $7',
        '*Dimas* _K_',
        'a|b',
        '50% & <b>',
        'www.contoh.com',
        'https://contoh.com/klaim',
        'a@b.id',
        r'$x$',
        r'\(x\)',
        '`kode`',
        '~~coret~~',
        '&#42;x&#42;',
        "Nu'man Al-Farabi",
        'José (kelas A)',
      ]) {
        final md = tabelPeringkatMarkdown([(peringkat: 1, nama: nama, skor: '700,00'), (peringkat: 2, nama: 'Budi S.', skor: '650,50')]);
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: Konten(md)))));
        await tester.pumpAndSettle();
        final tabel = tester.widget<Table>(find.byType(Table));
        expect(tabel.children, hasLength(3), reason: nama);
        expect(tabel.children.every((b) => b.children.length == 3), isTrue, reason: nama);
        final sel = [for (final t in tester.widgetList<RichText>(find.descendant(of: find.byType(Table), matching: find.byType(RichText)))) t.text];
        final teks = [for (final t in sel) t.toPlainText().replaceAll('\u200B', '')];
        expect(teks, contains(nama), reason: 'yang tampil: $teks');
        final miring = <TextSpan>[];
        for (final t in sel) {
          t.visitChildren((s) {
            if (s is TextSpan && s.style?.fontStyle == FontStyle.italic) miring.add(s);
            return true;
          });
        }
        expect(miring, isEmpty, reason: nama);
        await tester.tapAt(tester.getCenter(find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().replaceAll('\u200B', '') == nama)));
        await tester.pumpAndSettle();
        expect(dibuka, isEmpty, reason: '$nama tidak boleh menjadi tautan');
      }
    });

    test('peringkat tryout: nama biasa tidak berubah sama sekali (A-225)', () {
      for (final nama in ["Nu'man", 'M. Rizki', 'Ani-Budi', 'José', 'Siti A.', 'Budi (kelas A)']) {
        expect(tabelPeringkatMarkdown([(peringkat: 1, nama: nama, skor: '700,00')]).split('\n').last, '| 1 | $nama | 700,00 |');
      }
    });

    test('sisipkan blok di posisi kursor dengan baris kosong di sekitarnya', () {
      expect(sisipkanBlok('', -1, 'T'), (teks: 'T', kursor: 1));
      expect(sisipkanBlok('Awal', 4, 'T'), (teks: 'Awal\n\nT', kursor: 7));
      expect(sisipkanBlok('Awal\nAkhir', 5, 'T'), (teks: 'Awal\n\nT\n\nAkhir', kursor: 7));
    });
  });

  group('rute popup', () {
    test('hanya halaman anggota; tidak di tryout, absen, QR, admin, verifikasi, gerbang, atau formulir pendaftaran (A-194)', () {
      for (final j in ['/beranda', '/jadwal', '/perpustakaan', '/peringkat/riwayat', '/konsultasi', '/daftar', '/daftar/peserta', '/program/p1', '/kabar', '/sertifikat']) {
        expect(ruteBolehPopup(j), isTrue, reason: j);
      }
      for (final j in ['/', '/masuk', '/memuat', '/lengkapi-profil', '/ujian', '/ujian/u1/kerjakan/pu', '/absen', '/pertemuan/p1/a/qr', '/admin', '/admin/program/p1', '/v/abc', '/profil', '/berandaku', '/program/p1/daftar/peserta', '/program/p1/daftar/peserta/']) {
        expect(ruteBolehPopup(j), isFalse, reason: j);
      }
    });
  });
}
